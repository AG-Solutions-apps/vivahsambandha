import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../controllers/home_controller.dart';
import '../../vivah_app/core/api/api_client.dart';
import '../../vivah_app/core/api/api_service.dart';
import '../../vivah_app/core/services/firebase_notification_service.dart';
import '../../vivah_app/core/services/session_manager.dart';
import '../../vivah_app/models/user_model.dart';
import '../../vivah_app/views/home/vivah_home_screen.dart';
import '../../vivah_app/views/admin/admin_dashboard_screen.dart';
import '../../vivah_app/views/auth/otp_login_screen.dart';
import '../../vivah_app/views/auth/pending_status_screen.dart';

class SplashCommonPage extends StatefulWidget {
  const SplashCommonPage({super.key});

  @override
  State<SplashCommonPage> createState() => _SplashCommonPageState();
}

class _SplashCommonPageState extends State<SplashCommonPage>
    with SingleTickerProviderStateMixin {
  HomeController homeController = Get.put(HomeController());
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..forward();

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutBack),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeIn),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkLogin();
    });
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> checkLogin() async {
    try {
      await Future.delayed(const Duration(milliseconds: 2200));
      if (!mounted) return;

      final apiService = ApiService();
      final bool loggedIn = await SessionManager.instance.isLoggedIn();
      if (!mounted) return;

      if (loggedIn) {
        final user = await SessionManager.instance.getUser();
        if (user != null) {
          final token = await SessionManager.instance.getToken();
          if (token != null && token.isNotEmpty) {
            await ApiClient().setToken(token);
          }

          // Super Admin goes straight to Admin Dashboard
          if (user.isSuperAdmin) {
            try {
              FirebaseNotificationService.instance.configureUserTopics(user);
            } catch (_) {}
            Get.offAll(() => AdminDashboardScreen(user: user));
            return;
          }

          // For normal users & staff admins, verify live approval status on startup
          if (user.mobile.isNotEmpty) {
            try {
              final eligibility = await apiService.checkProfileLoginEligibility(
                user.mobile,
                persistAuthToken: true,
              );
              if (!mounted) return;

              if (eligibility['registered'] == true) {
                if (eligibility['allowed'] == true && eligibility['user'] is UserModel) {
                  final freshUser = eligibility['user'] as UserModel;
                  await SessionManager.instance.saveSession(
                    user: freshUser,
                    token: eligibility['token']?.toString() ?? token,
                  );
                  if (freshUser.isAdminOrSuperAdmin) {
                    Get.offAll(() => AdminDashboardScreen(user: freshUser));
                  } else {
                    Get.offAll(() => VivahHomeScreen(user: freshUser));
                  }
                  return;
                } else if (eligibility['allowed'] == false && eligibility['code'] != 500) {
                  final String status = eligibility['status']?.toString() ?? 'Pending';
                  final String msg = eligibility['message']?.toString() ??
                      'Your profile status is $status.';

                  await SessionManager.instance.destroySession(navigateToLogin: false);

                  if (status.toLowerCase() == 'pending') {
                    await SessionManager.instance.savePendingRegistration(
                      mobile: user.mobile,
                      name: user.name,
                      status: status,
                      message: msg,
                    );
                    Get.offAll(
                      () => PendingStatusScreen(
                        mobile: user.mobile,
                        name: user.name,
                        status: status,
                        statusMessage: msg,
                      ),
                    );
                  } else {
                    Get.offAll(() => const OtpLoginScreen());
                    Get.snackbar(
                      'Profile Status: $status',
                      msg,
                      backgroundColor: Colors.redAccent,
                      colorText: Colors.white,
                      snackPosition: SnackPosition.BOTTOM,
                      duration: const Duration(seconds: 4),
                    );
                  }
                  return;
                }
              }
            } catch (_) {}
          }

          // Offline / fallback check using cached user status
          if (!user.isApproved) {
            if (user.isPending) {
              Get.offAll(() => PendingStatusScreen(user: user, status: user.status));
            } else {
              await SessionManager.instance.destroySession(navigateToLogin: false);
              Get.offAll(() => const OtpLoginScreen());
            }
            return;
          }

          try {
            FirebaseNotificationService.instance.configureUserTopics(user);
          } catch (_) {}

          if (user.isAdminOrSuperAdmin) {
            Get.offAll(() => AdminDashboardScreen(user: user));
          } else {
            Get.offAll(() => VivahHomeScreen(user: user));
          }
          return;
        }
      }

      // Check if user recently registered and has a Pending profile waiting for approval
      final pendingInfo = await SessionManager.instance.getPendingRegistration();
      if (!mounted) return;

      if (pendingInfo != null) {
        final String pMobile = pendingInfo['mobile']?.toString() ?? '';
        final String pName = pendingInfo['name']?.toString() ?? 'Member';
        final String pStatus = pendingInfo['status']?.toString() ?? 'Pending';
        final String? pMessage = pendingInfo['message']?.toString();

        if (pMobile.isNotEmpty) {
          try {
            final eligibility = await apiService.checkProfileLoginEligibility(
              pMobile,
              persistAuthToken: true,
            );
            if (!mounted) return;

            if (eligibility['allowed'] == true &&
                eligibility['registered'] == true &&
                eligibility['user'] is UserModel) {
              final approvedUser = eligibility['user'] as UserModel;
              await SessionManager.instance.clearPendingRegistration();
              await SessionManager.instance.saveSession(
                user: approvedUser,
                token: eligibility['token']?.toString(),
              );
              if (approvedUser.isAdminOrSuperAdmin) {
                Get.offAll(() => AdminDashboardScreen(user: approvedUser));
              } else {
                Get.offAll(() => VivahHomeScreen(user: approvedUser));
              }
              return;
            } else if (eligibility['allowed'] == false && eligibility['code'] != 500) {
              final liveStatus = eligibility['status']?.toString() ?? pStatus;
              final liveMsg = eligibility['message']?.toString() ?? pMessage;
              if (liveStatus.toLowerCase() == 'pending') {
                Get.offAll(
                  () => PendingStatusScreen(
                    mobile: pMobile,
                    name: pName,
                    status: liveStatus,
                    statusMessage: liveMsg,
                  ),
                );
              } else {
                await SessionManager.instance.clearPendingRegistration();
                Get.offAll(() => const OtpLoginScreen());
                Get.snackbar(
                  'Profile Status: $liveStatus',
                  liveMsg ?? 'Your profile status is $liveStatus.',
                  backgroundColor: Colors.redAccent,
                  colorText: Colors.white,
                  snackPosition: SnackPosition.BOTTOM,
                  duration: const Duration(seconds: 4),
                );
              }
              return;
            }
          } catch (_) {}
        }

        Get.offAll(
          () => PendingStatusScreen(
            mobile: pMobile,
            name: pName,
            status: pStatus,
            statusMessage: pMessage,
          ),
        );
        return;
      }

      Get.offAll(() => const OtpLoginScreen());
    } catch (e) {
      debugPrint("Error in checkLogin: $e");
      if (mounted) {
        Get.offAll(() => const OtpLoginScreen());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Background Decorative Soft Radial Glow
          Positioned(
            top: -Get.height * 0.1,
            right: -Get.width * 0.2,
            child: Container(
              width: Get.width * 0.8,
              height: Get.width * 0.8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFFEBEE).withValues(alpha: 0.5),
              ),
            ),
          ),
          Positioned(
            bottom: -Get.height * 0.1,
            left: -Get.width * 0.2,
            child: Container(
              width: Get.width * 0.9,
              height: Get.width * 0.9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFFF8E1).withValues(alpha: 0.4),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 2),

                // Animated Centerpiece: Logo + Brand Identity
                AnimatedBuilder(
                  animation: _animController,
                  builder: (context, child) {
                    return FadeTransition(
                      opacity: _fadeAnimation,
                      child: ScaleTransition(
                        scale: _scaleAnimation,
                        child: child,
                      ),
                    );
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Big Sacred Logo Emblem with Soft Golden Halo
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 140,
                            height: 140,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFFFD54F).withValues(alpha: 0.25),
                                  blurRadius: 40,
                                  spreadRadius: 8,
                                ),
                              ],
                            ),
                          ),
                          Image.asset(
                            "assets/image/vs_app_logo.png",
                            height: 130,
                            fit: BoxFit.contain,
                          ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      // Brand Logo Text (Vivah Sambandh matching the exact uploaded image)
                      Image.asset(
                        "assets/image/vivahsambandh_brand_logo.png",
                        width: Get.width * 0.62,
                        fit: BoxFit.contain,
                      ),

                      const SizedBox(height: 14),

                      // Refined Golden Tagline
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 24,
                            height: 1,
                            color: const Color(0xFFC59B27).withValues(alpha: 0.5),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            "Connecting Hearts • Creating Destinies",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFC59B27),
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 24,
                            height: 1,
                            color: const Color(0xFFC59B27).withValues(alpha: 0.5),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Community Pills: Agarwal • Jain • Khandelwal • Maheshwari
                      _buildCommunityPills(),
                    ],
                  ),
                ),

                const Spacer(flex: 3),

                // Bottom Loading Status & Trust Badge
                Column(
                  children: [
                    // Subtle Loading Indicator
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF880E4F)),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Trust Badge Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFCE4EC),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFF8BBD0)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: Color(0xFF880E4F),
                          ),
                          SizedBox(width: 6),
                          Text(
                            "100% Verified Community Profiles",
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF880E4F),
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 28),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommunityPills() {
    const communities = ['Agarwal', 'Jain', 'Khandelwal', 'Maheshwari'];

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: communities.map((name) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFFE2C48D),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFC59B27).withValues(alpha: 0.08),
                blurRadius: 4,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 5.5,
                height: 5.5,
                decoration: const BoxDecoration(
                  color: Color(0xFFB8860B),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                name,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
