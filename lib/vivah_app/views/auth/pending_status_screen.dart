import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/api/api_service.dart';
import '../../core/services/session_manager.dart';
import '../../models/user_model.dart';
import '../admin/admin_dashboard_screen.dart';
import '../home/vivah_home_screen.dart';
import 'otp_login_screen.dart';

class PendingStatusScreen extends StatefulWidget {
  final UserModel? user;
  final String? mobile;
  final String? name;
  final String status;
  final String? statusMessage;

  const PendingStatusScreen({
    super.key,
    this.user,
    this.mobile,
    this.name,
    this.status = 'Pending',
    this.statusMessage,
  });

  @override
  State<PendingStatusScreen> createState() => _PendingStatusScreenState();
}

class _PendingStatusScreenState extends State<PendingStatusScreen> {
  final ApiService _apiService = ApiService();
  bool _isChecking = false;
  late String _currentStatus;
  late String _currentMessage;
  late String _displayName;
  late String _displayMobile;

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.user?.status ?? widget.status;
    _displayName = (widget.user?.name.isNotEmpty == true)
        ? widget.user!.name
        : (widget.name ?? 'Member');
    _displayMobile = (widget.user?.mobile.isNotEmpty == true)
        ? widget.user!.mobile
        : (widget.mobile ?? '');
    _currentMessage = (widget.statusMessage != null && widget.statusMessage!.trim().isNotEmpty)
        ? widget.statusMessage!.trim()
        : _defaultMessageForStatus(_currentStatus);
  }

  String _defaultMessageForStatus(String status) {
    switch (status.trim().toLowerCase()) {
      case 'hold':
        return 'Your profile is currently on Hold. Please contact support or wait for an administrator to reactivate your account.';
      case 'married':
        return 'Your profile status is marked as Married. Active matchmaking access is disabled for married profiles.';
      case 'cancel':
      case 'canceled':
        return 'Your profile has been canceled. Please contact the VivahSambandh support team for assistance.';
      case 'pending':
      default:
        return 'Your profile has been submitted and is currently pending approval. Once an administrator approves your profile, you can access all matches.';
    }
  }

  Color _statusColor(String status) {
    switch (status.trim().toLowerCase()) {
      case 'hold':
        return const Color(0xFF1976D2);
      case 'married':
        return const Color(0xFF8E24AA);
      case 'cancel':
      case 'canceled':
        return const Color(0xFFD32F2F);
      case 'pending':
      default:
        return const Color(0xFFE65100);
    }
  }

  IconData _statusIcon(String status) {
    switch (status.trim().toLowerCase()) {
      case 'hold':
        return Icons.pause_circle_filled_rounded;
      case 'married':
        return Icons.favorite_rounded;
      case 'cancel':
      case 'canceled':
        return Icons.cancel_rounded;
      case 'pending':
      default:
        return Icons.hourglass_top_rounded;
    }
  }

  Future<void> _checkStatusNow() async {
    if (_displayMobile.isEmpty) {
      Get.snackbar(
        'Mobile Missing',
        'Please return to Login to check status with your mobile number.',
        backgroundColor: Colors.redAccent,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    setState(() => _isChecking = true);

    try {
      final res = await _apiService.checkProfileLoginEligibility(
        _displayMobile,
        persistAuthToken: true,
      );

      if (!mounted) return;
      setState(() => _isChecking = false);

      if (res['allowed'] == true && res['registered'] == true) {
        UserModel? user = res['user'] as UserModel?;
        String? token = res['token']?.toString();

        if (user == null && res['otpCode'] != null && res['otpCode'].toString().isNotEmpty) {
          final loginRes = await _apiService.appLogin(
            mobile: _displayMobile,
            password: res['otpCode'].toString(),
            persistAuthToken: true,
          );
          if (loginRes['success'] == true && loginRes['user'] is UserModel) {
            user = loginRes['user'] as UserModel;
            token = loginRes['token']?.toString();
          } else {
            final msg = loginRes['message']?.toString() ?? 'Still awaiting approval.';
            setState(() {
              _currentStatus = loginRes['status']?.toString() ?? _currentStatus;
              _currentMessage = msg;
            });
            Get.snackbar(
              'Profile $_currentStatus',
              msg,
              backgroundColor: _statusColor(_currentStatus),
              colorText: Colors.white,
              snackPosition: SnackPosition.BOTTOM,
            );
            return;
          }
        }

        if (user != null && (user.isSuperAdmin || user.isApproved)) {
          await SessionManager.instance.clearPendingRegistration();
          await SessionManager.instance.saveSession(user: user, token: token);
          Get.snackbar(
            'Profile Approved',
            'Congratulations ${user.name}! Your profile is now Approved.',
            backgroundColor: const Color(0xFF4CAF50),
            colorText: Colors.white,
            snackPosition: SnackPosition.BOTTOM,
          );
          if (user.isAdminOrSuperAdmin) {
            Get.offAll(() => AdminDashboardScreen(user: user));
          } else {
            Get.offAll(() => VivahHomeScreen(user: user));
          }
          return;
        }
      }

      // Blocked / still pending or another non-approved status
      final String updatedStatus = res['status']?.toString() ?? _currentStatus;
      final String updatedMsg = res['message']?.toString().trim().isNotEmpty == true
          ? res['message'].toString().trim()
          : _defaultMessageForStatus(updatedStatus);

      setState(() {
        _currentStatus = updatedStatus;
        _currentMessage = updatedMsg;
      });

      await SessionManager.instance.savePendingRegistration(
        mobile: _displayMobile,
        name: _displayName,
        status: updatedStatus,
        message: updatedMsg,
      );

      Get.snackbar(
        'Profile Status: $updatedStatus',
        updatedMsg,
        backgroundColor: _statusColor(updatedStatus),
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 4),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isChecking = false);
      }
      Get.snackbar(
        'Check Failed',
        'Unable to verify status right now. Please try again.',
        backgroundColor: Colors.redAccent,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _backToLogin() async {
    await SessionManager.instance.clearPendingRegistration();
    await SessionManager.instance.destroySession(navigateToLogin: false);
    Get.offAll(() => const OtpLoginScreen());
  }

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(_currentStatus);
    final isPending = _currentStatus.trim().toLowerCase() == 'pending';

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            children: [
              // Brand Logo Top
              Image.asset(
                'assets/image/vs_app_logo.png',
                height: 76,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 10),
              Image.asset(
                'assets/image/vivahsambandh_brand_logo.png',
                width: 170,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 24),

              // Main Status Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: color.withValues(alpha: 0.25), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Animated/Halo Status Icon
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(color: color.withValues(alpha: 0.35), width: 2),
                      ),
                      child: Icon(
                        _statusIcon(_currentStatus),
                        color: color,
                        size: 44,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Status Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: color.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        'Profile Status: ${_currentStatus.toUpperCase()}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: color,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      isPending ? 'Profile Under Review' : 'Account Access Restricted',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 8),

                    if (_displayName.isNotEmpty || _displayMobile.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.person_outline_rounded, size: 16, color: Color(0xFF880E4F)),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _displayMobile.isNotEmpty
                                    ? '$_displayName • $_displayMobile'
                                    : _displayName,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    Text(
                      _currentMessage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFF475569),
                        height: 1.5,
                      ),
                    ),

                    if (isPending) ...[
                      const SizedBox(height: 22),
                      const Divider(color: Color(0xFFF1F5F9)),
                      const SizedBox(height: 14),
                      _buildProgressStep(
                        title: 'Registration Submitted',
                        subtitle: 'Your profile details and photos have been received.',
                        isDone: true,
                        isActive: false,
                      ),
                      const SizedBox(height: 10),
                      _buildProgressStep(
                        title: 'Admin Approval Pending',
                        subtitle: 'Our team verifies all profiles before making them live.',
                        isDone: false,
                        isActive: true,
                      ),
                      const SizedBox(height: 10),
                      _buildProgressStep(
                        title: 'Access Matches & Home',
                        subtitle: 'Available automatically once your status is Approved.',
                        isDone: false,
                        isActive: false,
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Refresh / Check Approval Status Button
              Container(
                width: double.infinity,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF880E4F), Color(0xFFE91E63)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF880E4F).withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _isChecking ? null : _checkStatusNow,
                    borderRadius: BorderRadius.circular(14),
                    child: Center(
                      child: _isChecking
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.refresh_rounded, color: Colors.white, size: 20),
                                SizedBox(width: 8),
                                Text(
                                  'Check Approval Status',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Back to Login Button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _isChecking ? null : _backToLogin,
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text(
                    'Back to Login',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF880E4F),
                    side: const BorderSide(color: Color(0xFF880E4F)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressStep({
    required String title,
    required String subtitle,
    required bool isDone,
    required bool isActive,
  }) {
    final Color stepColor = isDone
        ? const Color(0xFF4CAF50)
        : (isActive ? const Color(0xFFE65100) : const Color(0xFF94A3B8));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: stepColor.withValues(alpha: 0.14),
            shape: BoxShape.circle,
            border: Border.all(color: stepColor, width: 1.5),
          ),
          child: Icon(
            isDone
                ? Icons.check_rounded
                : (isActive ? Icons.hourglass_bottom_rounded : Icons.lock_outline_rounded),
            size: 13,
            color: stepColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDone || isActive ? const Color(0xFF1E293B) : const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
