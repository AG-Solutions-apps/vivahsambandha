import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../core/api/api_service.dart';
import '../core/services/firebase_auth_service.dart';
import '../core/services/firebase_notification_service.dart';
import '../core/services/session_manager.dart';
import '../models/user_model.dart';
import '../views/admin/admin_dashboard_screen.dart';
import '../views/auth/otp_login_screen.dart';
import '../views/auth/otp_verify_screen.dart';
import '../views/auth/pending_status_screen.dart';
import '../views/home/vivah_home_screen.dart';
import '../views/register/register_screen.dart';

class AuthController extends GetxController {
  final FirebaseAuthService _authService = FirebaseAuthService();
  final ApiService _apiService = ApiService();

  final TextEditingController phoneController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController otpController = TextEditingController();

  final RxString selectedCountryCode = '+91'.obs;
  final RxString verificationId = ''.obs;
  final RxnInt resendToken = RxnInt();
  final RxString serverOtpCode = ''.obs;
  final RxBool isExistingUser = false.obs;

  final RxBool isLoading = false.obs;
  final RxBool isOtpLoading = false.obs;
  final RxBool isPasswordVisible = false.obs;
  final RxInt selectedLoginMode = 1.obs; // OTP Login mode

  final RxInt countdown = 60.obs;
  final RxBool canResend = false.obs;
  Timer? _timer;

  String get fullPhoneNumber =>
      '${selectedCountryCode.value}${phoneController.text.trim()}';

  @override
  void onClose() {
    _timer?.cancel();
    phoneController.dispose();
    passwordController.dispose();
    otpController.dispose();
    super.onClose();
  }

  void startResendTimer() {
    _timer?.cancel();
    countdown.value = 60;
    canResend.value = false;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (countdown.value > 0) {
        countdown.value--;
      } else {
        canResend.value = true;
        timer.cancel();
      }
    });
  }

  /// Mobile & Password Login (Handles User Type 1, 2: Admin, 3: Super Admin)
  Future<void> loginWithPassword() async {
    final phone = phoneController.text.trim();
    final password = passwordController.text.trim();

    if (phone.isEmpty || phone.length < 10) {
      Get.snackbar(
        'Invalid Number',
        'Please enter a valid 10-digit mobile number.',
        backgroundColor: Colors.redAccent,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    if (password.isEmpty) {
      Get.snackbar(
        'Required Field',
        'Please enter your password.',
        backgroundColor: Colors.redAccent,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    isLoading.value = true;

    try {
      final deviceToken = await FirebaseNotificationService.instance.getFcmToken();
      final res = await _apiService.appLogin(
        mobile: phone,
        password: password,
        deviceId: deviceToken,
      );

      isLoading.value = false;

      if (res['success'] == true) {
        final UserModel user = res['user'] as UserModel;
        final String? token = res['token']?.toString();

        if (!user.isSuperAdmin && !user.isApproved) {
          if (user.isPending) {
            await SessionManager.instance.savePendingRegistration(
              mobile: user.mobile,
              name: user.name,
              status: user.status,
            );
            Get.offAll(
              () => PendingStatusScreen(
                user: user,
                status: user.status,
              ),
            );
          } else {
            await _apiService.logout();
            Get.snackbar(
              'Profile Status: ${user.status}',
              'Your profile is currently ${user.status}. Only Approved profiles can log in.',
              backgroundColor: _statusSnackbarColor(user.status),
              colorText: Colors.white,
              snackPosition: SnackPosition.BOTTOM,
              duration: const Duration(seconds: 4),
            );
          }
          return;
        }

        // Persist session to local storage
        await SessionManager.instance.saveSession(user: user, token: token);

        Get.snackbar(
          'Login Successful',
          'Welcome back, ${user.name}!',
          backgroundColor: const Color(0xFF4CAF50),
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
        );

        routeUserByRole(user);
      } else {
        final String errMsg = res['message']?.toString() ?? 'Invalid credentials. Please try again.';
        final String? errStatus = res['status']?.toString() ?? _apiService.inferStatusFromMessage(errMsg);
        Get.snackbar(
          errStatus != null ? 'Profile Status: $errStatus' : 'Login Failed',
          errMsg,
          backgroundColor: _statusSnackbarColor(errStatus),
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 4),
        );
      }
    } catch (e) {
      isLoading.value = false;
      Get.snackbar(
        'Error',
        e.toString(),
        backgroundColor: Colors.redAccent,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Color _statusSnackbarColor(String? status) {
    switch (status?.trim().toLowerCase()) {
      case 'pending':
        return const Color(0xFFE65100);
      case 'hold':
        return const Color(0xFF1976D2);
      case 'married':
        return const Color(0xFF8E24AA);
      case 'cancel':
      case 'canceled':
        return const Color(0xFFD32F2F);
      default:
        return Colors.redAccent;
    }
  }

  /// Trigger sending OTP via Firebase after verifying eligibility & profile status via checkMobile
  Future<void> sendOtp() async {
    final phone = phoneController.text.trim();
    if (phone.isEmpty || phone.length < 10) {
      Get.snackbar(
        'Invalid Number',
        'Please enter a valid 10-digit mobile number.',
        backgroundColor: Colors.redAccent,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    isLoading.value = true;

    // Check profile registration & approval status BEFORE sending OTP
    try {
      final eligibility = await _apiService.checkProfileLoginEligibility(
        phone,
        persistAuthToken: false,
      );

      if (eligibility['allowed'] != true) {
        isLoading.value = false;
        final String? profileStatus = eligibility['status']?.toString();
        final String msg = eligibility['message']?.toString().trim().isNotEmpty == true
            ? eligibility['message'].toString().trim()
            : 'Unable to proceed with login. Please try again.';
        final String title = (profileStatus != null && profileStatus.isNotEmpty)
            ? 'Profile Status: $profileStatus'
            : 'Cannot Proceed';

        Get.snackbar(
          title,
          msg,
          backgroundColor: _statusSnackbarColor(profileStatus),
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 4),
        );
        return; // Block OTP dispatch for Pending, Hold, Married, Cancel, etc.
      }

      if (eligibility['registered'] == true) {
        isExistingUser.value = true;
        serverOtpCode.value = eligibility['otpCode']?.toString() ?? '';
      } else {
        isExistingUser.value = false;
        serverOtpCode.value = '';
      }
    } catch (e) {
      isLoading.value = false;
      debugPrint("Error checking mobile eligibility during sendOtp: $e");
      Get.snackbar(
        'Verification Error',
        'Could not verify mobile status. Please check your connection and try again.',
        backgroundColor: Colors.redAccent,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    await _authService.sendOtp(
      phoneNumber: fullPhoneNumber,
      resendToken: resendToken.value,
      onCodeSent: (String vId, int? token) {
        isLoading.value = false;
        verificationId.value = vId;
        resendToken.value = token;
        startResendTimer();

        Get.snackbar(
          'OTP Sent',
          'Verification code sent to $fullPhoneNumber',
          backgroundColor: const Color(0xFF4CAF50),
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
        );

        Get.to(() => const OtpVerifyScreen());
      },
      onVerificationFailed: (String errorMessage) {
        isLoading.value = false;
        // If Firebase phone verification encounters network error/fails, but server code is available
        if (serverOtpCode.value.isNotEmpty) {
          startResendTimer();
          Get.snackbar(
            'Verification Required',
            'Please enter the 6-character code sent to proceed.',
            backgroundColor: const Color(0xFFC2185B),
            colorText: Colors.white,
            snackPosition: SnackPosition.BOTTOM,
            duration: const Duration(seconds: 4),
          );
          Get.to(() => const OtpVerifyScreen());
          return;
        }

        Get.snackbar(
          'Verification Failed',
          errorMessage,
          backgroundColor: Colors.redAccent,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 4),
        );
      },
      onAutoVerified: (PhoneAuthCredential credential) async {
        isLoading.value = false;
        try {
          await FirebaseAuth.instance.signInWithCredential(credential);
          Get.snackbar(
            'Success',
            'Phone number automatically verified!',
            backgroundColor: const Color(0xFF4CAF50),
            colorText: Colors.white,
            snackPosition: SnackPosition.BOTTOM,
          );
          _navigateToNextStep();
        } catch (e) {
          debugPrint("Auto verify error: $e");
        }
      },
      onCodeAutoRetrievalTimeout: (String vId) {
        verificationId.value = vId;
      },
    );
  }

  /// Resend OTP
  Future<void> resendOtp() async {
    if (!canResend.value) return;
    await sendOtp();
  }

  /// Verify entered Code
  Future<void> verifyOtp() async {
    final code = otpController.text.trim();
    if (code.isEmpty || code.length < 6) {
      Get.snackbar(
        'Invalid Code',
        'Please enter the complete 6-character verification code.',
        backgroundColor: Colors.redAccent,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    isOtpLoading.value = true;

    // Check if entered code matches CRM server temporary verification code
    if (serverOtpCode.value.isNotEmpty &&
        code.toUpperCase() == serverOtpCode.value.toUpperCase()) {
      isOtpLoading.value = false;
      Get.snackbar(
        'Verified',
        'Mobile number successfully verified!',
        backgroundColor: const Color(0xFF4CAF50),
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
      await _navigateToNextStep();
      return;
    }

    // Try verifying via Firebase Auth
    if (verificationId.value.isNotEmpty) {
      try {
        final userCredential = await _authService.verifyOtp(
          verificationId: verificationId.value,
          smsCode: code,
        );

        if (userCredential.user != null) {
          isOtpLoading.value = false;
          Get.snackbar(
            'Verified',
            'Mobile number successfully verified!',
            backgroundColor: const Color(0xFF4CAF50),
            colorText: Colors.white,
            snackPosition: SnackPosition.BOTTOM,
          );
          await _navigateToNextStep();
          return;
        }
      } on FirebaseAuthException catch (e) {
        if (serverOtpCode.value.isNotEmpty &&
            code.toUpperCase() == serverOtpCode.value.toUpperCase()) {
          isOtpLoading.value = false;
          await _navigateToNextStep();
          return;
        }
        isOtpLoading.value = false;
        String msg = 'Incorrect code entered. Please check and try again.';
        if (e.message != null) msg = e.message!;
        Get.snackbar(
          'Verification Failed',
          msg,
          backgroundColor: Colors.redAccent,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
        );
        return;
      } catch (e) {
        if (serverOtpCode.value.isNotEmpty &&
            code.toUpperCase() == serverOtpCode.value.toUpperCase()) {
          isOtpLoading.value = false;
          await _navigateToNextStep();
          return;
        }
        isOtpLoading.value = false;
        Get.snackbar(
          'Error',
          e.toString(),
          backgroundColor: Colors.redAccent,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
        );
        return;
      }
    }

    // If server code matched fallback
    if (serverOtpCode.value.isNotEmpty &&
        code.toUpperCase() == serverOtpCode.value.toUpperCase()) {
      isOtpLoading.value = false;
      await _navigateToNextStep();
      return;
    }

    isOtpLoading.value = false;
    Get.snackbar(
      'Verification Failed',
      'Session expired or incorrect code. Please try again.',
      backgroundColor: Colors.redAccent,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  /// Role-based screen navigation: User Type 1 -> User Home (only if Approved), User Type 2/3 -> Admin Dashboard
  void routeUserByRole(UserModel user, {String? statusMessage}) {
    if (user.isSuperAdmin || (user.isAdmin && user.isApproved)) {
      Get.offAll(() => AdminDashboardScreen(user: user));
    } else if (!user.isApproved) {
      if (user.isPending) {
        SessionManager.instance.savePendingRegistration(
          mobile: user.mobile,
          name: user.name,
          status: user.status,
          message: statusMessage,
        );
        Get.offAll(
          () => PendingStatusScreen(
            user: user,
            mobile: user.mobile,
            name: user.name,
            status: user.status,
            statusMessage: statusMessage,
          ),
        );
      } else {
        SessionManager.instance.destroySession(navigateToLogin: false);
        Get.snackbar(
          'Profile Status: ${user.status}',
          statusMessage ?? 'Your profile is currently ${user.status}. Only Approved profiles can log in.',
          backgroundColor: _statusSnackbarColor(user.status),
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 4),
        );
        Get.offAll(() => const OtpLoginScreen());
      }
    } else {
      Get.offAll(() => VivahHomeScreen(user: user));
    }
  }

  Future<void> _navigateToNextStep() async {
    _timer?.cancel();
    final phone = phoneController.text.trim();

    try {
      final eligibility = await _apiService.checkProfileLoginEligibility(
        phone,
        persistAuthToken: true,
      );

      if (eligibility['registered'] == true) {
        if (eligibility['allowed'] == true) {
          UserModel? user = eligibility['user'] as UserModel?;
          String? token = eligibility['token']?.toString();

          if (user == null) {
            final otpPass = serverOtpCode.value.isNotEmpty
                ? serverOtpCode.value
                : (eligibility['otpCode']?.toString() ?? '');
            if (otpPass.isNotEmpty) {
              final fcmToken = await FirebaseNotificationService.instance.getFcmToken();
              final loginRes = await _apiService.appLogin(
                mobile: phone,
                password: otpPass,
                deviceId: fcmToken,
                persistAuthToken: true,
              );
              if (loginRes['success'] == true && loginRes['user'] is UserModel) {
                user = loginRes['user'] as UserModel;
                token = loginRes['token']?.toString();
              } else {
                final errMsg = loginRes['message']?.toString() ?? 'Unable to verify profile.';
                final errStatus = loginRes['status']?.toString() ?? _apiService.inferStatusFromMessage(errMsg);
                if (errStatus?.toLowerCase() == 'pending') {
                  await SessionManager.instance.savePendingRegistration(
                    mobile: phone,
                    name: 'Member',
                    status: 'Pending',
                    message: errMsg,
                  );
                  Get.offAll(() => PendingStatusScreen(
                        mobile: phone,
                        status: 'Pending',
                        statusMessage: errMsg,
                      ));
                  return;
                }
                Get.snackbar(
                  errStatus != null ? 'Profile Status: $errStatus' : 'Login Blocked',
                  errMsg,
                  backgroundColor: _statusSnackbarColor(errStatus),
                  colorText: Colors.white,
                  snackPosition: SnackPosition.BOTTOM,
                  duration: const Duration(seconds: 4),
                );
                Get.offAll(() => const OtpLoginScreen());
                return;
              }
            }
          }

          if (user != null) {
            if (!user.isSuperAdmin && !user.isApproved) {
              routeUserByRole(user);
              return;
            }
            await SessionManager.instance.saveSession(user: user, token: token);
            Get.snackbar(
              'Welcome Back',
              'Logged in successfully as ${user.name}',
              backgroundColor: const Color(0xFF4CAF50),
              colorText: Colors.white,
              snackPosition: SnackPosition.BOTTOM,
            );
            routeUserByRole(user);
            return;
          }
        } else {
          // Registered user is blocked (Pending, Hold, Married, Cancel, etc.)
          final String? status = eligibility['status']?.toString();
          final String msg = eligibility['message']?.toString() ?? 'Profile access restricted.';
          if (status?.toLowerCase() == 'pending') {
            await SessionManager.instance.savePendingRegistration(
              mobile: phone,
              name: (eligibility['user'] is UserModel) ? (eligibility['user'] as UserModel).name : 'Member',
              status: 'Pending',
              message: msg,
            );
            Get.offAll(() => PendingStatusScreen(
                  user: eligibility['user'] as UserModel?,
                  mobile: phone,
                  status: 'Pending',
                  statusMessage: msg,
                ));
            return;
          }

          Get.snackbar(
            status != null ? 'Profile Status: $status' : 'Access Restricted',
            msg,
            backgroundColor: _statusSnackbarColor(status),
            colorText: Colors.white,
            snackPosition: SnackPosition.BOTTOM,
            duration: const Duration(seconds: 4),
          );
          Get.offAll(() => const OtpLoginScreen());
          return;
        }
      }
    } catch (e) {
      debugPrint("Error checking existing user on OTP verify: $e");
    }

    // Only if user is confirmed NOT registered (404), route to registration
    Get.offAll(() => RegisterScreen(verifiedMobile: phone));
  }
}
