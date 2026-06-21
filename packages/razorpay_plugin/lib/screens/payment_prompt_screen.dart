import 'package:flutter/material.dart';
import '../src/payment_service.dart';
import '../razorpay_auth_capture.dart';

/// Payment Prompt Screen
/// WF-20: Receiver clicks "Pay ₹9" to reserve item
class PaymentPromptScreen extends StatefulWidget {
  final String donationId;
  final String donorId;
  final String donorName;
  final String itemTitle;
  final String userPhone;
  final String userEmail;
  final VoidCallback? onSuccess;
  final VoidCallback? onError;
  final VoidCallback? onCancel;

  const PaymentPromptScreen({
    super.key,
    required this.donationId,
    required this.donorId,
    required this.donorName,
    required this.itemTitle,
    required this.userPhone,
    required this.userEmail,
    this.onSuccess,
    this.onError,
    this.onCancel,
  });

  @override
  State<PaymentPromptScreen> createState() => _PaymentPromptScreenState();
}

class _PaymentPromptScreenState extends State<PaymentPromptScreen> {
  late final PaymentService _paymentService;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _paymentService = RazorpayAuthCapture().createPaymentService();
    _paymentService.init();
  }

  @override
  void dispose() {
    _paymentService.dispose();
    super.dispose();
  }

  Future<void> _startPayment() async {
    setState(() {
      _isLoading = true;
    });

    await _paymentService.startPayment(
      donationId: widget.donationId,
      donorId: widget.donorId,
      userPhone: widget.userPhone,
      userEmail: widget.userEmail,
      onSuccess: (orderId, dynamicKey) {
        widget.onSuccess?.call();
        _showSuccessDialog();
      },
      onError: (errorMessage) {
        widget.onError?.call();
        _showErrorDialog(errorMessage);
      },
    );

    setState(() {
      _isLoading = false;
    });
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Payment Successful'),
        content: const Text(
          'Your payment has been completed. Pickup code will be sent shortly.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Payment Failed'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reserve Item')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.lock_outline, size: 80, color: Colors.orange),
            const SizedBox(height: 24),
            Text(
              'Reserve ${widget.itemTitle}',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              'From: ${widget.donorName}',
              style: const TextStyle(fontSize: 18),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange),
              ),
              child: Column(
                children: [
                  const Text(
                    'Reservation Fee',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '₹9',
                    style: TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'This fee is non-refundable and helps us maintain the platform. Once paid, you\'ll receive the donor\'s contact details to coordinate pickup.',
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            const Text(
              'By paying the reservation fee, you confirm that you will pick up the item within 24 hours.',
              style: TextStyle(fontSize: 14, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const Spacer(),
            ElevatedButton(
              onPressed: _isLoading ? null : _startPayment,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text(
                      'PAY ₹9',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
