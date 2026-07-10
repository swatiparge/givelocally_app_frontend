import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/auth_provider.dart';
import '../../utils/transaction_debug.dart';
import '../../utils/pickup_verification_helper.dart';
import 'verification_success_screen.dart';
import '../chat/chat_screen.dart';
import 'package:url_launcher/url_launcher.dart';

class CompletePickupScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> donation;

  const CompletePickupScreen({super.key, required this.donation});

  @override
  ConsumerState<CompletePickupScreen> createState() =>
      _CompletePickupScreenState();
}

class _CompletePickupScreenState extends ConsumerState<CompletePickupScreen> {
  final List<TextEditingController> _controllers = List.generate(
    4,
    (index) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(4, (index) => FocusNode());
  bool _isLoading = false;

  @override
  void dispose() {
    for (var controller in _controllers) {
      controller.dispose();
    }
    for (var node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _onChanged(String value, int index) {
    if (value.length > 1) {
      _controllers[index].text = value.substring(value.length - 1);
      _controllers[index].selection = const TextSelection.collapsed(offset: 1);
      value = _controllers[index].text;
    }
    if (value.isNotEmpty && index < 3) {
      _focusNodes[index + 1].requestFocus();
    }
    if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
    setState(() {}); // Refresh to update box borders
  }

  Future<void> _verifyAndComplete() async {
    // Check mounted BEFORE using context
    if (!mounted) return;

    final code = _controllers.map((c) => c.text).join();
    if (code.length < 4) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please enter the 4-digit code")),
        );
      }
      return;
    }

    setState(() => _isLoading = true);

    // Capture ScaffoldMessenger before any async gaps to avoid "deactivated widget" errors
    final messenger = ScaffoldMessenger.of(context);

    try {
      // Use 'id' or 'donationId' if available
      final donationId = widget.donation['id'] ?? widget.donation['donationId'];
      if (donationId == null) {
        throw Exception("Donation ID not found in record");
      }

      // DEBUG: Log transaction details
      await TransactionDebugHelper.debugTransaction(donationId);

      final currentUserId = ref.read(userIdProvider);
      // Backend uses 'donorId' consistently now
      final donorId = widget.donation['donorId'] ?? widget.donation['userId'];

      if (currentUserId == null) {
        throw Exception("Please log in to verify the pickup");
      }

      if (donorId != null && donorId != currentUserId) {
        debugPrint(
          "ID Mismatch: donation.donorId($donorId) != currentUserId($currentUserId)",
        );
        throw Exception("Only the donor can verify pickup codes");
      }

      // Step 1: Fetch transaction from Firestore using donationId
      // Try different field names that might be used
      debugPrint("=== PICKUP DEBUG ===");
      debugPrint("Looking for transaction with donationId: $donationId");
      debugPrint("Current user ID: $currentUserId");

      // First try: Query by donationId (camelCase)
      var transactionQuery = await FirebaseFirestore.instance
          .collection('transactions')
          .where('donationId', isEqualTo: donationId)
          .limit(1)
          .get();

      // Second try: Query by donation_id (snake_case) if first fails
      if (transactionQuery.docs.isEmpty) {
        debugPrint(
          "No transaction found with 'donationId', trying 'donation_id'...",
        );
        transactionQuery = await FirebaseFirestore.instance
            .collection('transactions')
            .where('donation_id', isEqualTo: donationId)
            .limit(1)
            .get();
      }

      // Third try: Query all transactions and filter in memory (for debugging)
      if (transactionQuery.docs.isEmpty) {
        debugPrint(
          "No transaction found with either field name. Fetching all transactions...",
        );
        final allTransactions = await FirebaseFirestore.instance
            .collection('transactions')
            .limit(10)
            .get();

        debugPrint("Found ${allTransactions.docs.length} total transactions");
        for (var doc in allTransactions.docs) {
          final data = doc.data();
          debugPrint(
            "Transaction ${doc.id}: donationId=${data['donationId']}, donation_id=${data['donation_id']}, status=${data['payment_status']}",
          );
        }
      }

      if (transactionQuery.docs.isEmpty) {
        throw Exception(
          "No transaction found for this donation. The receiver may not have paid the promise fee yet.",
        );
      }

      final transactionData = transactionQuery.docs.first.data();
      final transactionDonorId = transactionData['donorId'] as String?;
      final paymentStatus = transactionData['payment_status'] as String?;

      debugPrint(
        "Found transaction: donorId=$transactionDonorId, currentUserId=$currentUserId, paymentStatus=$paymentStatus",
      );

      // Check payment status
      if (paymentStatus == 'cancelled') {
        throw Exception("This pickup has already been completed.");
      }

      // Accept both 'authorized' (auth & capture model) and 'captured' (immediate charge model)
      if (paymentStatus != 'authorized' && paymentStatus != 'captured') {
        throw Exception(
          "Invalid transaction status: $paymentStatus. The receiver may not have paid the promise fee yet.",
        );
      }

      // Verify current user is the donor
      if (transactionDonorId != currentUserId) {
        throw Exception(
          "Permission denied. Only the donor can verify this pickup.",
        );
      }
      final transactionPickupCode = transactionData['pickup_code'] as String?;
      final pickupCodeUsed =
          transactionData['pickup_code_used'] as bool? ?? false;
      final expiresAt = transactionData['pickup_code_expires'];

      // Step 2: Validate pickup code
      debugPrint(
        "Validating pickup code: entered='$code', expected='$transactionPickupCode'",
      );

      if (transactionPickupCode == null || transactionPickupCode.isEmpty) {
        throw Exception(
          "Pickup code not found in transaction. Please contact support.",
        );
      }

      if (pickupCodeUsed) {
        throw Exception("This pickup has already been completed.");
      }

      if (transactionPickupCode != code) {
        debugPrint(
          "❌ CODE MISMATCH: entered='$code' != expected='$transactionPickupCode'",
        );
        throw Exception(
          "Invalid pickup code. Please check with the receiver and try again.",
        );
      }

      debugPrint("✅ Pickup code validated successfully");
      debugPrint("📞 Calling Cloud Function verifyPickupCode...");
      debugPrint("   donationId: $donationId");
      debugPrint("   pickupCode: $code");
      debugPrint("   currentUserId: $currentUserId");

      // Step 3: Check expiration
      if (expiresAt != null) {
        DateTime expiry;
        if (expiresAt is Timestamp) {
          expiry = expiresAt.toDate();
        } else {
          expiry = DateTime.now().add(const Duration(hours: 24));
        }

        if (DateTime.now().isAfter(expiry)) {
          throw Exception("This pickup code has expired");
        }
      }

      // Step 4: Call Cloud Function to verify and complete
      debugPrint("🔐 Authentication check before Cloud Function call:");
      debugPrint("   User authenticated: ${currentUserId != null}");
      debugPrint("   User UID: $currentUserId");

      final HttpsCallable callable = FirebaseFunctions.instanceFor(
        region: 'asia-southeast1',
      ).httpsCallable('verifyPickupCode');

      debugPrint("📤 Sending request to Cloud Function...");

      final result = await callable.call({
        'donationId': donationId,
        'pickupCode': code,
      });

      final data = result.data;
      bool success = false;
      String? message;

      if (data is Map) {
        success = data['success'] == true;
        message = data['message'];
      }

      if (success) {
        try {
          final batch = FirebaseFirestore.instance.batch();
          
          // Award karma to donor
          batch.update(
            FirebaseFirestore.instance.collection('users').doc(currentUserId),
            {
              'karma_points': FieldValue.increment(100),
              'total_donations': FieldValue.increment(1),
            },
          );
          
          // Award karma to receiver
          final receiverId = transactionData['receiverId'];
          if (receiverId != null) {
            batch.update(
              FirebaseFirestore.instance.collection('users').doc(receiverId.toString()),
              {
                'karma_points': FieldValue.increment(10),
                'total_received': FieldValue.increment(1),
              },
            );
          }
          await batch.commit();
          debugPrint("✅ Karma points awarded successfully!");
        } catch (e) {
          debugPrint("Failed to update karma points locally: $e");
        }

        if (mounted) {
          await Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  VerificationSuccessScreen(donation: widget.donation),
            ),
          );
        }
      } else {
        throw Exception(
          message ?? "Invalid verification code. Please try again.",
        );
      }
    } on FirebaseFunctionsException catch (e) {
      debugPrint("❌ FirebaseFunctionsException:");
      debugPrint("   Code: ${e.code}");
      debugPrint("   Message: ${e.message}");
      debugPrint("   Details: ${e.details}");

      // FALLBACK: If Cloud Function fails with permission-denied, try direct verification
      if (e.code == 'permission-denied' || e.code == 'not-found') {
        debugPrint("🔄 Cloud Function failed, trying direct verification...");

        try {
          final donationId =
              widget.donation['id'] ?? widget.donation['donationId'];
          final currentUserId = ref.read(userIdProvider);

          if (donationId != null && currentUserId != null) {
            final code = _controllers.map((c) => c.text).join();

            await PickupVerificationHelper.verifyPickupDirectly(
              donationId: donationId,
              pickupCode: code,
              userId: currentUserId,
            );

            // Success! Navigate to success screen
            if (mounted) {
              await Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      VerificationSuccessScreen(donation: widget.donation),
                ),
              );
            }
            return; // Exit early on success
          }
        } catch (directError) {
          debugPrint("❌ Direct verification also failed: $directError");
          // Continue to show original error below
        }
      }

      if (mounted) {
        String errorMsg = "Verification failed";

        if (e.code == 'permission-denied') {
          errorMsg =
              "Permission denied. The Cloud Function rejected your call.\n\nPlease check:\n1. You're logged in as the donor\n2. The donation's donorId matches your user ID\n3. Try the 'Use Direct Verification' button below.";
        } else if (e.code == 'unauthenticated') {
          errorMsg = "Please log in to verify the pickup.";
        } else if (e.code == 'invalid-argument') {
          errorMsg = "Invalid pickup code. Please check with the receiver.";
        } else if (e.code == 'not-found') {
          errorMsg =
              "No pending pickup found. The transaction may have expired.";
        } else if (e.code == 'failed-precondition') {
          errorMsg = "This pickup code has expired. Please contact support.";
        } else if (e.code == 'already-exists') {
          errorMsg = "This pickup has already been completed.";
        } else if (e.message != null) {
          errorMsg = e.message!;
        }

        messenger.showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.donation['title'] ?? "Item";
    String area = "Unknown Location";
    final d = widget.donation;
    if (d['location'] is Map && d['location']['city'] != null) {
      area = d['location']['city'].toString();
    } else if (d['city'] != null) {
      area = d['city'].toString();
    } else if (d['address'] != null) {
      area = d['address'].toString().split(',').first;
    } else if (d['area'] != null) {
      area = d['area'].toString();
    } else if (d['location_name'] != null) {
      area = d['location_name'].toString();
    }
    final category =
        widget.donation['category']?.toString().toUpperCase() ?? "ITEM";
    final images = widget.donation['images'] as List?;
    final imageUrl = (images != null && images.isNotEmpty) ? images.first : "";

    final isCodeComplete = _controllers.every((c) => c.text.isNotEmpty);

    return Scaffold(
      backgroundColor: const Color(0xFFF2F4F2),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leadingWidth: 70,
        leading: Padding(
          padding: const EdgeInsets.only(left: 20.0, top: 8, bottom: 8),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF2F4F2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.arrow_back,
                color: Colors.black,
                size: 20,
              ),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Complete Pickup",
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              "Verify receiver's code to handover",
              style: TextStyle(
                color: Colors.blueGrey.shade400,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // Item Summary Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 15,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: imageUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: imageUrl,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                            memCacheWidth: 144,
                          )
                        : Container(
                            width: 72,
                            height: 72,
                            color: Colors.grey.shade100,
                            child: const Icon(Icons.image, color: Colors.grey),
                          ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF2F9F2),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.bolt,
                                    color: Color(0xFF2D8C50),
                                    size: 12,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    category,
                                    style: const TextStyle(
                                      color: Color(0xFF2D8C50),
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF2F9F2),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0xFFBBE5CE),
                                ),
                              ),
                              child: const Text(
                                "READY",
                                style: TextStyle(
                                  color: Color(0xFF2D8C50),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: Color(0xFF2D8C50),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              area,
                              style: TextStyle(
                                color: Colors.blueGrey.shade400,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 48),

            // Icon with glowing background
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF1E4B33).withOpacity(0.2),
                    Colors.transparent,
                  ],
                  stops: const [0.4, 1.0],
                ),
              ),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(
                    color: Color(0xFF1E4B33),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.security, // or verified_user
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            const Text(
              "Ask the receiver:",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "\"What is your pickup code?\"",
              style: TextStyle(
                fontSize: 16,
                color: Colors.blueGrey.shade600,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 32),

            // OTP Input
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(4, (index) => _buildOtpBox(index)),
            ),
            const SizedBox(height: 32),
            // Dot indicator removed

            // Button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton.icon(
                onPressed: _isLoading ? null : _verifyAndComplete,
                icon: Icon(
                  Icons.verified_user_outlined,
                  color: isCodeComplete
                      ? Colors.white
                      : const Color(0xFF5E9873),
                  size: 20,
                ),
                label: Text(
                  "Verify & Complete",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isCodeComplete
                        ? Colors.white
                        : const Color(0xFF5E9873),
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isCodeComplete
                      ? const Color(0xFF1E4B33)
                      : const Color(0xFFD4E5D9),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () async {
                final Uri emailUri = Uri(
                  scheme: 'mailto',
                  path: 'support@givelocally.app',
                  query: 'subject=Issue%20with%20Pickup%20Code',
                );
                try {
                  if (await canLaunchUrl(emailUri)) {
                    await launchUrl(emailUri);
                  }
                } catch (e) {
                  debugPrint("Could not launch email: $e");
                }
              },
              child: Text(
                "Having trouble with the code?",
                style: TextStyle(
                  color: Colors.blueGrey.shade400,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.blueGrey.shade400,
                  decorationStyle: TextDecorationStyle.dashed,
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Chat with receiver card
            InkWell(
              onTap: () {
                final donationId =
                    widget.donation['id'] ??
                    widget.donation['donationId'] ??
                    '';
                if (donationId.isNotEmpty) {
                  // Navigate to chat
                  _navigateToChat(donationId, title, imageUrl);
                }
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F9F2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.chat_bubble_outline,
                        color: Color(0xFF2D8C50),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Chat with receiver",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: Colors.black,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Ask them to resend the pickup code",
                            style: TextStyle(
                              color: Colors.blueGrey.shade400,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: Colors.blueGrey.shade300),
                  ],
                ),
              ),
            ),

            // Removed Direct Verification & DEBUG INFO sections
          ],
        ),
      ),
    );
  }

  Widget _buildOtpBox(int index) {
    final bool hasValue = _controllers[index].text.isNotEmpty;
    return Container(
      width: 72,
      height: 72,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasValue ? const Color(0xFF2D8C50) : const Color(0xFFE5E7EB),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: RawKeyboardListener(
        focusNode: FocusNode(),
        onKey: (event) {
          if (event is RawKeyDownEvent && event.logicalKey == LogicalKeyboardKey.backspace) {
            if (_controllers[index].text.isEmpty && index > 0) {
              _focusNodes[index - 1].requestFocus();
            }
          }
        },
        child: TextField(
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          onChanged: (val) => _onChanged(val, index),
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          textAlignVertical: TextAlignVertical.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, height: 1.0),
          decoration: const InputDecoration(
            counterText: "",
            border: InputBorder.none,
            contentPadding: EdgeInsets.zero,
            isDense: true,
            hintText: "-",
            hintStyle: TextStyle(color: Color(0xFFD1D5DB)),
          ),
        ),
      ),
    );
  }

  void _navigateToChat(String donationId, String title, String imageUrl) {
    final currentUserId = ref.read(userIdProvider);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          donationId: donationId,
          itemName: title,
          itemImage: imageUrl,
          requesterId: currentUserId,
        ),
      ),
    );
  }
}
