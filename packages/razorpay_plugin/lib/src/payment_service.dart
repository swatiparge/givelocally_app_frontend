import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../models/payment_models.dart';

/// Service for handling Razorpay payments
class PaymentService {
  final RazorpayConfig config;

  PaymentService(this.config);

  /// Initialize Razorpay (platform-specific)
  void init() {
    if (!kIsWeb) {
      // Mobile initialization if needed
    }
  }

  /// Dispose resources
  void dispose() {
    if (!kIsWeb) {
      // Mobile cleanup if needed
    }
  }

  /// Start payment flow
  /// Returns order ID on success
  Future<String?> startPayment({
    required String donationId,
    required String userPhone,
    required String userEmail,
    required String donorId,
    required PaymentSuccessCallback onSuccess,
    required PaymentErrorCallback onError,
  }) async {
    try {
      // Step 1: Generate unique idempotency key
      final String idempotencyKey = const Uuid().v4();

      // Step 2: Call Cloud Function to create order
      final HttpsCallable callable = FirebaseFunctions.instanceFor(
        region: config.functionRegion,
      ).httpsCallable('createPaymentOrder');

      final result = await callable.call({
        'donationId': donationId,
        'donorId': donorId,
        'idempotencyKey': idempotencyKey,
        'amount': config.amount,
      });

      final data = result.data as Map<dynamic, dynamic>;

      if (data['success'] == true) {
        // Step 3: Open Razorpay Checkout
        onSuccess(data['orderId'] ?? '', data['key_id'] ?? config.keyId);
        return data['orderId'] as String?;
      } else {
        onError('Failed to initiate payment order.');
        return null;
      }
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Cloud Function Error: ${e.code} - ${e.message}');
      onError('Error connecting to server: ${e.message}');
      return null;
    } catch (e) {
      debugPrint('Payment Init Error: $e');
      onError('Error connecting to server.');
      return null;
    }
  }

  /// Verify pickup code (for donor)
  Future<bool> verifyPickupCode({
    required String donationId,
    required String pickupCode,
    String? errorMessage,
  }) async {
    try {
      final HttpsCallable callable = FirebaseFunctions.instanceFor(
        region: config.functionRegion,
      ).httpsCallable('verifyPickupCode');

      final result = await callable.call({
        'donationId': donationId,
        'pickupCode': pickupCode,
      });

      final data = result.data as Map<dynamic, dynamic>;
      return data['success'] == true;
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Verify Error: ${e.code} - ${e.message}');
      return false;
    } catch (e) {
      debugPrint('Verify Error: $e');
      return false;
    }
  }

  /// Get transaction by ID
  Stream<RazorpayTransaction?> getTransaction(String transactionId) {
    return FirebaseFirestore.instance
        .collection('transactions')
        .doc(transactionId)
        .snapshots()
        .map((doc) {
      if (!doc.exists) return null;
      return RazorpayTransaction.fromFirestore(
        doc.data() as Map<String, dynamic>,
        doc.id,
      );
    });
  }

  /// Get all transactions for a user
  Stream<List<RazorpayTransaction>> getUserTransactions(String userId) {
    return FirebaseFirestore.instance
        .collection('transactions')
        .where('receiverId', isEqualTo: userId)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => RazorpayTransaction.fromFirestore(doc.data(), doc.id))
          .toList();
    });
  }

  /// Start RSVP flow for events
  /// Returns order ID on success
  Future<String?> rsvpEvent({
    required String eventId,
    required String idempotencyKey,
    required PaymentSuccessCallback onSuccess,
    required PaymentErrorCallback onError,
  }) async {
    try {
      // Use generic createPaymentOrder for events too
      final HttpsCallable callable = FirebaseFunctions.instanceFor(
        region: config.functionRegion,
      ).httpsCallable('createPaymentOrder');

      final result = await callable.call({
        'donationId': eventId, // Passing eventId as the target ID
        'idempotencyKey': idempotencyKey,
        'amount': config.amount, // ₹9 (900 paise)
      });

      final data = result.data as Map<dynamic, dynamic>;

      if (data['success'] == true) {
        onSuccess(data['orderId'] ?? '', data['key_id'] ?? config.keyId); // createPaymentOrder returns 'orderId'
        return data['orderId'] as String?;
      } else {
        onError(data['message'] ?? 'Failed to initiate RSVP order.');
        return null;
      }
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Cloud Function Error: ${e.code} - ${e.message}');
      onError('Error connecting to server: ${e.message}');
      return null;
    } catch (e) {
      debugPrint('RSVP Init Error: $e');
      onError('Error connecting to server.');
      return null;
    }
  }

  /// Cancel RSVP
  Future<bool> cancelRsvp(String eventId) async {
    try {
      final HttpsCallable callable = FirebaseFunctions.instanceFor(
        region: config.functionRegion,
      ).httpsCallable('cancelRsvp');

      final result = await callable.call({'eventId': eventId});
      final data = result.data as Map<dynamic, dynamic>;
      return data['success'] == true;
    } catch (e) {
      debugPrint('Cancel RSVP Error: $e');
      return false;
    }
  }

  /// Check-in attendee
  Future<bool> checkInRsvp(String eventId, String userId) async {
    try {
      final HttpsCallable callable = FirebaseFunctions.instanceFor(
        region: config.functionRegion,
      ).httpsCallable('checkInRsvp');

      final result = await callable.call({
        'eventId': eventId,
        'userId': userId,
      });
      final data = result.data as Map<dynamic, dynamic>;
      return data['success'] == true;
    } catch (e) {
      debugPrint('Check-in Error: $e');
      return false;
    }
  }
}
