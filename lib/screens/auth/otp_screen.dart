import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/auth_provider.dart';
import 'package:givelocally_app/utils/constants.dart';
import 'location_confirmation_screen.dart';
import '../home/home_screen.dart';

class OTPScreen extends ConsumerStatefulWidget {
  final String phoneNumber;

  const OTPScreen({super.key, required this.phoneNumber});

  @override
  ConsumerState<OTPScreen> createState() => _OTPScreenState();
}

class _OTPScreenState extends ConsumerState<OTPScreen> {
  // Individual controllers and focus nodes for each OTP digit
  final List<TextEditingController> _controllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());

  bool _isLoading = false;
  int _resendTimer = 60;
  bool _canResend = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _startResendTimer();
    // Auto-focus the first field
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNodes[0].requestFocus();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  // ==========================================
  // GET FULL OTP STRING
  // ==========================================

  String get _otpValue => _controllers.map((c) => c.text).join();

  // ==========================================
  // HANDLE DIGIT INPUT
  // ==========================================

  void _onDigitChanged(int index, String value) {
    if (_disposed) return;

    if (value.length == 1) {
      // Digit entered → move to next field
      if (index < 5) {
        _focusNodes[index + 1].requestFocus();
      } else {
        // Last digit entered → unfocus and verify
        _focusNodes[index].unfocus();
        final otp = _otpValue;
        if (otp.length == 6) {
          _verifyOTP(otp);
        }
      }
    }
  }

  // ==========================================
  // HANDLE BACKSPACE via KeyEvent
  // ==========================================

  KeyEventResult _handleKeyEvent(int index, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.backspace) {
      if (_controllers[index].text.isEmpty && index > 0) {
        // Current field is empty → go back and clear previous
        _controllers[index - 1].clear();
        _focusNodes[index - 1].requestFocus();
        return KeyEventResult.handled;
      } else if (_controllers[index].text.isNotEmpty) {
        // Current field has a digit → clear it
        _controllers[index].clear();
        setState(() {});
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  // ==========================================
  // CLEAR ALL FIELDS
  // ==========================================

  void _clearAll() {
    for (final c in _controllers) {
      c.clear();
    }
    if (mounted && !_disposed) {
      _focusNodes[0].requestFocus();
    }
  }

  // ==========================================
  // RESEND TIMER
  // ==========================================

  void _startResendTimer() {
    if (_disposed) return;

    if (mounted) {
      setState(() {
        _resendTimer = 60;
        _canResend = false;
      });
    }

    _runTimer();
  }

  void _runTimer() async {
    while (_resendTimer > 0 && !_disposed && mounted) {
      await Future.delayed(const Duration(seconds: 1));

      if (_disposed || !mounted) break;

      setState(() {
        _resendTimer--;
        if (_resendTimer == 0) {
          _canResend = true;
        }
      });
    }
  }

  // ==========================================
  // VERIFY OTP
  // ==========================================

  Future<void> _verifyOTP(String otp) async {
    if (otp.length != 6 || _disposed) return;

    setState(() => _isLoading = true);

    try {
      final authService = ref.read(authServiceProvider);

      bool success = await authService.verifyOTP(otp);

      if (!mounted || _disposed) return;

      if (success) {
        final userModel = authService.userModel;
        final isNewUser =
            userModel == null ||
            userModel.name == null ||
            userModel.name!.isEmpty;

        if (isNewUser) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (context) => const LocationConfirmationScreen(),
            ),
          );
        } else {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (context) => const HomeScreen()),
          );
        }
      } else {
        _showError(authService.error ?? 'Invalid OTP');
        _clearAll();
      }
    } catch (e) {
      if (!mounted || _disposed) return;
      _showError(e.toString());
      _clearAll();
    } finally {
      if (mounted && !_disposed) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ==========================================
  // RESEND OTP
  // ==========================================

  Future<void> _resendOTP() async {
    if (!_canResend || _disposed) return;

    setState(() => _isLoading = true);

    try {
      final authService = ref.read(authServiceProvider);

      bool success = await authService.sendOTPWithFirebase(widget.phoneNumber);

      if (!mounted || _disposed) return;

      if (success) {
        _startResendTimer();
        _clearAll();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('OTP sent successfully'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (!mounted || _disposed) return;
      _showError('Failed to resend OTP');
    } finally {
      if (mounted && !_disposed) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ==========================================
  // SHOW ERROR
  // ==========================================

  void _showError(String message) {
    if (_disposed || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  // ==========================================
  // BUILD SINGLE OTP BOX
  // ==========================================

  Widget _buildOTPBox(int index) {
    final bool hasFocus = _focusNodes[index].hasFocus;
    final bool hasValue = _controllers[index].text.isNotEmpty;

    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(
          left: index == 0 ? 0 : 4,
          right: index == 5 ? 0 : 4,
        ),
        child: KeyboardListener(
          focusNode: FocusNode(), // wrapper focus node for key events
          onKeyEvent: (event) => _handleKeyEvent(index, event),
          child: TextField(
            controller: _controllers[index],
            focusNode: _focusNodes[index],
            textAlign: TextAlign.center,
            maxLength: 1,
            enabled: !_isLoading,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(1),
            ],
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimay,
            ),
            decoration: InputDecoration(
              counterText: '',
              filled: true,
              fillColor: hasValue
                  ? AppColors.primary.withOpacity(0.05)
                  : AppColors.background,
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: hasValue ? AppColors.primary : AppColors.divider,
                  width: 1.5,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: AppColors.primary,
                  width: 2,
                ),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.divider),
              ),
            ),
            onChanged: (value) => _onDigitChanged(index, value),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (!_disposed) {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSpacing.xl),

              const Text('Verify your phone', style: AppTextStyles.heading1),

              const SizedBox(height: AppSpacing.sm),

              Text(
                'We sent an OTP to ${widget.phoneNumber}',
                style: AppTextStyles.bodySecondary,
              ),

              const SizedBox(height: AppSpacing.xl),

              // OTP INPUT - Custom smooth implementation
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(6, (index) => _buildOTPBox(index)),
              ),

              const SizedBox(height: AppSpacing.xl),

              if (_isLoading)
                const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),

              const SizedBox(height: AppSpacing.lg),

              // RESEND OTP
              Center(
                child: _canResend
                    ? TextButton(
                        onPressed: _resendOTP,
                        child: const Text(
                          'Resend OTP',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      )
                    : Text(
                        'Resend OTP in $_resendTimer seconds',
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
              ),

              const SizedBox(height: AppSpacing.lg),

              // CHANGE NUMBER
              Center(
                child: TextButton(
                  onPressed: () {
                    if (!_disposed) {
                      Navigator.pop(context);
                    }
                  },
                  child: const Text(
                    'Change phone number',
                    style: TextStyle(fontSize: 14, color: AppColors.primary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
