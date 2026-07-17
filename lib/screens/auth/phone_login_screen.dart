import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'package:flutter/gestures.dart';
import '../profile/legal_document_screen.dart';
import 'otp_screen.dart';

import '../../providers/auth_provider.dart';
import 'package:givelocally_app/utils/constants.dart';

// ============================================
// PHONE LOGIN SCREEN (WF-01)
// User enters phone number and requests OTP
// ============================================

class PhoneLoginScreen extends ConsumerStatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  ConsumerState<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends ConsumerState<PhoneLoginScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _phoneController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  bool _isButtonEnabled = false;
  String _loadingMessage = '';
  Timer? _timer1;
  Timer? _timer2;

  // Animation controller
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _phoneController.addListener(_onPhoneChanged);

    // Smooth entrance animation
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic));
    _animController.forward();
  }

  @override
  void dispose() {
    _phoneController.removeListener(_onPhoneChanged);
    _phoneController.dispose();
    _animController.dispose();
    _timer1?.cancel();
    _timer2?.cancel();
    super.dispose();
  }

  void _onPhoneChanged() {
    final text = _phoneController.text.trim();
    final shouldEnable = text.length == 10 && RegExp(r'^[6-9]').hasMatch(text);
    if (shouldEnable != _isButtonEnabled) {
      setState(() => _isButtonEnabled = shouldEnable);
    }
  }

  // ==========================================
  // VALIDATE PHONE NUMBER
  // ==========================================

  String? _validatePhone(String? value) {
    if (value == null || value.isEmpty) {
      return 'Phone number is required.';
    }

    // Must be exactly 10 digits
    if (value.length != 10) {
      return 'Phone number must be 10 digits';
    }

    // Must start with 6-9 (valid Indian mobile number)

    if (!RegExp(r'^[6-9]').hasMatch(value)) {
      return 'Invalid phone number';
    }

    return null;
  }

  // ==========================================
  // SEND OTP
  // ==========================================

  Future<void> _sendOTP() async {
    // Validate Form
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Format phone number: +91XXXXXXXXXX
    final phoneNumber = '+91${_phoneController.text.trim()}';

    setState(() {
      _isLoading = true;
      _loadingMessage = 'Verifying device securely...';
    });

    _timer1 = Timer(const Duration(seconds: 4), () {
      if (mounted && _isLoading) {
        setState(() => _loadingMessage = 'Generating secure token...');
      }
    });

    _timer2 = Timer(const Duration(seconds: 8), () {
      if (mounted && _isLoading) {
        setState(() => _loadingMessage = 'Sending SMS...');
      }
    });

    try {
      // Use Riverpod to access AuthService
      final authService = ref.read(authServiceProvider);

      // Send OTP (Firebase Primary, Twilio fallback)

      bool sucess = await authService.sendOTPWithFirebase(phoneNumber);
      if (sucess && mounted) {
        // Navigate to OTP Screen

        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => OTPScreen(phoneNumber: phoneNumber),
          ),
        );
      } else if (mounted) {
        _showError(authService.error ?? 'Failed to send OTP. Please try again.');
      }
    } catch (e) {
      if (mounted) {
        _showError(e.toString());
      }
    } finally {
      _timer1?.cancel();
      _timer2?.cancel();
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ==========================================
  // SHOW ERROR DIALOG
  // ==========================================

  void _showError(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F8F5),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // ==========================================
            // DARK GREEN CURVED HEADER WITH LOGO
            // ==========================================
            SizedBox(
              height: screenHeight * 0.32,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Dark green background with curve
                  ClipPath(
                    clipper: _HeaderCurveClipper(),
                    child: Container(
                      height: screenHeight * 0.32,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF1B5E20),
                            Color(0xFF2E7D32),
                            Color(0xFF1B4332),
                          ],
                        ),
                      ),
                      // Subtle decorative circles
                      child: Stack(
                        children: [
                          Positioned(
                            top: -40,
                            left: -30,
                            child: Container(
                              width: 180,
                              height: 180,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withOpacity(0.05),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 30,
                            right: -50,
                            child: Container(
                              width: 200,
                              height: 200,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withOpacity(0.04),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Logo positioned at the bottom center of the curve
                  Positioned(
                    bottom: -30,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.15),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Image.asset(
                          'assets/app_icon.png',
                          width: 64,
                          height: 64,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 48),

            // ==========================================
            // FORM CONTENT WITH ANIMATIONS
            // ==========================================
            FadeTransition(
              opacity: _fadeAnim,
              child: SlideTransition(
                position: _slideAnim,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28.0),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Hero text
                        const Text(
                          'Give locally,\nimpact globally.',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                            letterSpacing: -0.5,
                            color: AppColors.textPrimay,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Join the community and start making a difference today. Enter your phone number to continue.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w400,
                          ),
                        ),

                        const SizedBox(height: 28),

                        // Phone input row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Country code box
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('🇮🇳', style: TextStyle(fontSize: 20)),
                                  const SizedBox(width: 6),
                                  const Text(
                                    '+91',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF212121),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.keyboard_arrow_down, size: 18, color: Colors.grey.shade500),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Phone number input
                            Expanded(
                              child: TextFormField(
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                maxLength: 10,
                                autofocus: false,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 1.5,
                                  color: Color(0xFF212121),
                                ),
                                decoration: InputDecoration(
                                  hintText: '98765 43210',
                                  hintStyle: TextStyle(
                                    color: Colors.grey.shade400,
                                    letterSpacing: 1.5,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w400,
                                  ),
                                  counterText: '',
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 16,
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(color: AppColors.primary.withOpacity(0.4), width: 1.5),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(color: AppColors.primary, width: 2),
                                  ),
                                  errorBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(color: Colors.red, width: 1.5),
                                  ),
                                  focusedErrorBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(color: Colors.red, width: 2),
                                  ),
                                ),
                                validator: _validatePhone,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Privacy note card
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.shield_outlined, size: 14, color: AppColors.primary.withOpacity(0.5)),
                              const SizedBox(width: 8),
                              Text(
                                'Your number is never shared with anyone',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.primary.withOpacity(0.7),
                                ),
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: screenHeight * 0.08),

                        // ==========================================
                        // SEND OTP BUTTON (Disabled/Enabled)
                        // ==========================================
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                          width: double.infinity,
                          height: 56,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: _isButtonEnabled && !_isLoading
                                ? [
                                    BoxShadow(
                                      color: AppColors.primary.withOpacity(0.3),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ]
                                : [],
                          ),
                          child: ElevatedButton(
                            onPressed: (_isButtonEnabled && !_isLoading) ? _sendOTP : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2E7D32),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              disabledBackgroundColor: AppColors.primary.withOpacity(0.15),
                              disabledForegroundColor: AppColors.primary.withOpacity(0.4),
                            ),
                            child: _isLoading
                                ? Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        _loadingMessage,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'Send OTP',
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.3,
                                          color: _isButtonEnabled
                                              ? Colors.white
                                              : AppColors.primary.withOpacity(0.4),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        Icons.arrow_forward,
                                        size: 20,
                                        color: _isButtonEnabled
                                            ? Colors.white
                                            : AppColors.primary.withOpacity(0.4),
                                      ),
                                    ],
                                  ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Clean Terms formatting
                        Center(
                          child: Text.rich(
                            TextSpan(
                              text: 'By continuing, you agree to our ',
                              style: TextStyle(
                                color: Colors.grey.shade500,
                                fontSize: 13,
                                height: 1.6,
                                fontWeight: FontWeight.w400,
                              ),
                              children: [
                                TextSpan(
                                  text: 'Terms',
                                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700),
                                  recognizer: TapGestureRecognizer()
                                    ..onTap = () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => const LegalDocumentScreen(
                                            title: 'Terms of Service',
                                            content: '''TERMS OF SERVICE
Last Updated: June 2025

1. ACCEPTANCE OF TERMS
By downloading, accessing, or using the GiveLocally mobile application ("App"), you agree to be bound by these Terms of Service ("Terms"). If you do not agree, please do not use the App.

2. ABOUT GIVELOCALLY
GiveLocally is a hyperlocal donation platform that connects donors with nearby receivers for free goods including furniture, food, appliances, books, stationery, and blood donation requests. GiveLocally does not own, sell, or trade any items listed on the platform.

3. ELIGIBILITY
You must be at least 18 years old and a resident of India to use GiveLocally. By registering, you confirm that the information you provide is accurate and complete.

4. USER ACCOUNTS
• You must register using a valid Indian mobile number (+91).
• You are responsible for maintaining the confidentiality of your account.
• You may not create multiple accounts or impersonate others.
• We reserve the right to suspend or terminate accounts that violate these Terms.

5. PROMISE FEE (₹9)
• A non-refundable promise fee of ₹9 is charged to receivers upon reserving an item.
• This fee is designed to reduce no-shows and ensure commitment.
• The fee is captured immediately via Razorpay upon reservation.
• The fee is NOT a purchase price — all items on GiveLocally are donated for free.
• Forfeited fees (from no-shows) help sustain platform operations.

6. DONATIONS & LISTINGS
• Donors must only list items they legally own and are willing to give away for free.
• All item descriptions and photos must be accurate and honest.
• Food donations must comply with food safety guidelines (minimum 2-hour expiry window, fresh photos only).
• Blood donation requests require valid hospital documentation and may be subject to admin review.
• GiveLocally reserves the right to remove any listing that violates community guidelines.

7. PICKUP PROCESS
• Upon successful reservation, receivers receive a one-time pickup code.
• The donor verifies this code at the time of pickup to complete the transaction.
• Pickup must be completed within the agreed time window (default: 24 hours).
• Failure to pick up an item results in forfeiture of the promise fee and a karma penalty.

8. KARMA & TRUST SYSTEM
• Users earn karma points for successful donations and pickups.
• No-shows, fake listings, and abuse result in karma deductions.
• Users with low trust scores may face restrictions including admin review for certain actions.
• The karma system is designed to maintain community trust and safety.

9. PROHIBITED CONDUCT
You agree NOT to:
• List illegal, hazardous, or stolen items.
• Post false or misleading blood donation requests.
• Harass, threaten, or abuse other users.
• Manipulate ratings, reviews, or the karma system.
• Use the platform for commercial purposes or resale.
• Attempt to circumvent the promise fee system.

10. DISPUTES
• Users may file disputes through the in-app dispute system.
• Disputes are reviewed by GiveLocally administrators.
• Admin decisions on disputes are final.
• Evidence (photos, chat logs) may be required for dispute resolution.

11. LIMITATION OF LIABILITY
• GiveLocally is a platform connecting donors and receivers. We do not guarantee the quality, safety, or condition of donated items.
• We are not responsible for any loss, injury, or damage arising from transactions between users.
• Our total liability shall not exceed the amount of promise fees paid by you in the last 12 months.

12. INTELLECTUAL PROPERTY
All content, trademarks, and intellectual property on the GiveLocally platform are owned by GiveLocally. You may not copy, modify, or distribute any part of the App without written permission.

13. MODIFICATIONS
We reserve the right to modify these Terms at any time. Continued use of the App after changes constitutes acceptance of the updated Terms.

14. GOVERNING LAW
These Terms are governed by the laws of India. Any disputes shall be subject to the exclusive jurisdiction of the courts in Mumbai, Maharashtra.

15. CONTACT US
For questions about these Terms, please contact us at:
support@givelocally.in''',
                                          ),
                                        ),
                                      );
                                    },
                                ),
                                const TextSpan(text: ' & '),
                                TextSpan(
                                  text: 'Privacy Policy',
                                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700),
                                  recognizer: TapGestureRecognizer()
                                    ..onTap = () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => const LegalDocumentScreen(
                                            title: 'Privacy Policy',
                                            content: '''PRIVACY POLICY
Last Updated: June 2025

GiveLocally ("we", "our", "us") is committed to protecting your privacy. This Privacy Policy explains how we collect, use, and safeguard your personal information when you use our mobile application.

1. INFORMATION WE COLLECT

a) Information You Provide:
• Phone number (used for account registration and OTP verification)
• Name and profile photo
• Blood group
• Donation listings (item descriptions, photos, location)
• Chat messages with other users
• Dispute reports and evidence

b) Information Collected Automatically:
• Device information (model, OS version)
• Approximate location (for showing nearby donations)
• App usage data and interaction patterns
• Crash reports and performance data

c) Payment Information:
• Payment transactions are processed securely through Razorpay.
• We do NOT store your credit card, debit card, or UPI details on our servers.
• We only retain transaction IDs and payment status for record-keeping.

2. HOW WE USE YOUR INFORMATION

We use your information to:
• Verify your identity through phone number and OTP.
• Display nearby donations based on your location.
• Facilitate communication between donors and receivers.
• Process promise fee payments (₹9) via Razorpay.
• Calculate and maintain your karma score and trust rating.
• Send notifications about your donations, reservations, and pickups.
• Resolve disputes and enforce community guidelines.
• Improve app performance and user experience.

3. LOCATION DATA
• We collect location data ONLY when you actively use the app to browse nearby donations or set a pickup location.
• We use bounding-box geospatial queries — your exact GPS coordinates are approximated, not pinpointed.
• Geocoding (converting coordinates to addresses) is performed only when you confirm a pickup location.
• Location data is cached locally to minimize external API calls.
• We do NOT track your location in the background.

4. DATA SHARING

We do NOT sell your personal data. We may share limited information with:
• Other Users: Your name, profile photo, karma score, and listing details are visible to other users. Your phone number is shared only after a successful reservation.
• Razorpay: Payment processing partner (subject to Razorpay\'s privacy policy).
• Google Maps: For map display and geocoding (subject to Google\'s privacy policy).
• Firebase (Google): For authentication, database, notifications, and analytics.
• Law Enforcement: If required by law or to protect the safety of our users.

5. DATA SECURITY
• All data is transmitted over encrypted connections (HTTPS/TLS).
• OTPs are hashed using bcrypt and never stored in plain text.
• Pickup codes are stored in private collections accessible only to the donor and receiver involved.
• Firestore security rules ensure users can only access their own transaction data.
• We implement rate limiting on OTP requests and sensitive operations.

6. DATA RETENTION
• Active account data is retained as long as your account is active.
• Deleted accounts: Personal data is removed within 30 days of account deletion.
• Transaction records may be retained for up to 2 years for legal and financial compliance.
• Chat messages are retained for 90 days after a transaction is completed.
• Anonymized analytics data may be retained indefinitely.

7. YOUR RIGHTS

You have the right to:
• Access: Request a copy of your personal data.
• Correction: Update or correct inaccurate information through your profile settings.
• Deletion: Request deletion of your account and associated data.
• Opt-out: Disable non-essential notifications through app settings.
• Portability: Request your data in a machine-readable format.

To exercise any of these rights, contact us at privacy@givelocally.in.

8. CHILDREN\'S PRIVACY
GiveLocally is not intended for users under 18 years of age. We do not knowingly collect information from children. If we learn that we have collected data from a child, we will delete it promptly.

9. THIRD-PARTY LINKS
Our app may contain links to third-party services. We are not responsible for the privacy practices of these external services.

10. COOKIES & TRACKING
The GiveLocally mobile app does not use browser cookies. We use Firebase Analytics for anonymous usage tracking to improve app performance.

11. CHANGES TO THIS POLICY
We may update this Privacy Policy from time to time. We will notify you of significant changes through in-app notifications. Continued use of the App after changes constitutes acceptance.

12. CONTACT US
For any privacy-related questions or concerns:
Email: privacy@givelocally.in
Address: Mumbai, Maharashtra, India

By using GiveLocally, you acknowledge that you have read and understood this Privacy Policy.''',
                                          ),
                                        ),
                                      );
                                    },
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),

                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// CUSTOM CLIPPER FOR CURVED HEADER
// ==========================================
class _HeaderCurveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, size.height - 60);
    path.quadraticBezierTo(
      size.width / 2,
      size.height + 20,
      size.width,
      size.height - 60,
    );
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
