import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:razorpay_auth_capture/razorpay_auth_capture.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../providers/auth_provider.dart';
import '../../providers/donations_provider.dart';
import '../../services/api_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ReserveItemScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> donation;

  const ReserveItemScreen({super.key, required this.donation});

  @override
  ConsumerState<ReserveItemScreen> createState() => _ReserveItemScreenState();
}

class _ReserveItemScreenState extends ConsumerState<ReserveItemScreen> {
  late Razorpay _razorpay;
  late PaymentService _paymentService;
  bool _isLoading = false;
  String _pickupMethod = 'self'; // 'self' or 'third_party'

  final Color primaryGreen = const Color(0xFF66BB6A);
  final Color backgroundGrey = const Color(0xFFF8F9FA);

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);

    _paymentService = PaymentService(
      RazorpayConfig(
        keyId: dotenv.env['RAZORPAY_KEY_ID'] ?? '', // Dynamically fetched from backend
        amount: 900,
        merchantName: 'GiveLocally',
      ),
    );
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) {
    setState(() => _isLoading = true);
    _finalizeReservation(response);
  }

  Future<void> _finalizeReservation(PaymentSuccessResponse response) async {
    final donationId =
        widget.donation['id'] ?? widget.donation['donationId'] ?? '';
    final currentUser = ref.read(userModelProvider).valueOrNull;
    final receiverId = currentUser?.uid ?? '';

    debugPrint('═══════════════════════════════════════');
    debugPrint('RESERVE FLOW START');
    debugPrint('  donationId  : "$donationId"');
    debugPrint('  receiverId  : "$receiverId"');
    debugPrint('  paymentId   : "${response.paymentId}"');
    debugPrint('  orderId     : "${response.orderId}"');
    debugPrint('  donation keys: ${widget.donation.keys.toList()}');
    debugPrint('═══════════════════════════════════════');

    if (donationId.isEmpty) {
      debugPrint('ERROR: donationId is empty — cannot reserve');
      if (mounted) setState(() => _isLoading = false);
      if (mounted) _showErrorDialog('Reservation failed: donation ID missing. Payment was captured but item not reserved. Please contact support.');
      return;
    }

    bool cloudFnSucceeded = false;
    String cloudFnMessage = '';

    // Step 1: Try the cloud function (creates transaction doc + updates donation status)
    try {
      debugPrint('RESERVE: calling createTransactionOnPayment...');
      final callable = FirebaseFunctions.instanceFor(region: 'asia-southeast1')
          .httpsCallable('createTransactionOnPayment');
      final result = await callable.call({
        'donationId': donationId,
        'razorpayPaymentId': response.paymentId ?? '',
        'razorpayOrderId': response.orderId ?? '',
        'promiseFee': 9,
      });
      final data = result.data as Map?;
      cloudFnMessage = data?['message']?.toString() ?? 'success';
      debugPrint('RESERVE: createTransactionOnPayment succeeded: $data');
      cloudFnSucceeded = true;
    } on FirebaseFunctionsException catch (e) {
      cloudFnMessage = '${e.code}: ${e.message}';
      debugPrint('RESERVE: createTransactionOnPayment FirebaseFunctionsException: code=${e.code} message=${e.message}');
    } catch (e) {
      cloudFnMessage = e.toString();
      debugPrint('RESERVE: createTransactionOnPayment exception: $e');
    }

    // Step 2: If cloud function succeeded but returned "Transaction already exists",
    // the donation status was NOT re-updated. Fix it with a direct write.
    // Also covers the case where the function failed entirely.
    bool firestoreUpdateSucceeded = false;
    String firestoreError = '';
    try {
      await FirebaseFirestore.instance
          .collection('donations')
          .doc(donationId)
          .update({
        'status': 'reserved',
        'claimed_by': receiverId,
        'address_visible': true,
      });
      firestoreUpdateSucceeded = true;
      debugPrint('RESERVE: Firestore direct update succeeded (cloudFn=$cloudFnSucceeded msg="$cloudFnMessage")');
    } catch (e) {
      firestoreError = e.toString();
      debugPrint('RESERVE: Firestore direct update FAILED: $e');
    }

    debugPrint('═══════════════════════════════════════');
    debugPrint('RESERVE SUMMARY');
    debugPrint('  cloudFn     : $cloudFnSucceeded ($cloudFnMessage)');
    debugPrint('  firestoreOk : $firestoreUpdateSucceeded');
    if (firestoreError.isNotEmpty) debugPrint('  fsError     : $firestoreError');
    debugPrint('═══════════════════════════════════════');

    // Step 3: Verify the actual Firestore state (source of truth)
    bool actuallyReserved = false;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('donations')
          .doc(donationId)
          .get();
      final currentStatus = snap.data()?['status']?.toString() ?? '';
      actuallyReserved = ['reserved', 'pending_pickup', 'payment_authorized', 'completed']
          .contains(currentStatus);
      debugPrint('RESERVE: actual donation status = "$currentStatus" (isReserved=$actuallyReserved)');
    } catch (e) {
      debugPrint('RESERVE: could not verify donation status: $e');
      // If we can't read it, trust the cloud function result
      actuallyReserved = cloudFnSucceeded;
    }

    // Step 4: Refresh all providers so home/view-all screens update in real-time
    ref.read(donationRefreshProvider.notifier).refresh();
    ApiService().clearReceivedItemsCache();
    ApiService().clearNearbyDonationsCache();

    if (mounted) setState(() => _isLoading = false);

    if (actuallyReserved) {
      if (mounted) _showSuccessDialog();
    } else {
      if (mounted) _showErrorDialog(
        'Payment captured but reservation failed.\n\n'
        'Cloud function: $cloudFnMessage\n\n'
        'Please contact support with your payment ID: ${response.paymentId}',
      );
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    setState(() => _isLoading = false);
    _showErrorDialog(response.message ?? 'Payment failed');
  }

  void _handleExternalWallet(ExternalWalletResponse response) {}

  Future<void> _processPayment() async {
    setState(() => _isLoading = true);
    final user = ref.read(userModelProvider).valueOrNull;

    if (user == null) {
      _showErrorDialog('Please log in to reserve items');
      setState(() => _isLoading = false);
      return;
    }

    final donationId =
        widget.donation['id'] ?? widget.donation['donationId'] ?? '';
    final donorId =
        widget.donation['donorId'] ?? widget.donation['donor_id'] ?? widget.donation['userId'] ?? '';

    debugPrint('PAYMENT START: donationId="$donationId" donorId="$donorId" userId="${user.uid}"');

    try {
      await _paymentService.startPayment(
        donationId: donationId,
        donorId: donorId,
        userPhone: user.phone,
        userEmail: user.email ?? 'user@givelocally.app',
        onSuccess: (orderId, dynamicKey) {
          debugPrint('PAYMENT: createPaymentOrder succeeded, orderId="$orderId" — opening Razorpay');
          final email = (user.email?.isNotEmpty == true) ? user.email! : 'user@givelocally.app';
          final phone = (user.phone.isNotEmpty) ? user.phone : '';
          var options = {
            'key': dynamicKey,
            'amount': 900,
            'name': 'GiveLocally',
            'order_id': orderId,
            'description': 'Reservation Fee',
            'prefill': {'contact': phone, 'email': email},
            'theme': {'color': '#66BB6A'},
          };
          debugPrint('PAYMENT: Razorpay options = $options');
          _razorpay.open(options);
        },
        onError: (err) {
          debugPrint('PAYMENT: createPaymentOrder FAILED: $err');
          setState(() => _isLoading = false);
          _showErrorDialog(err);
        },
      );
    } catch (e) {
      setState(() => _isLoading = false);
      _showErrorDialog('Could not initiate payment');
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: primaryGreen.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_circle, color: primaryGreen, size: 64),
            ),
            const SizedBox(height: 24),
            const Text(
              "Reservation Confirmed!",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                color: Color(0xFF1A1C1E),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              "Your item has been reserved successfully. You can now coordinate the pickup.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.blueGrey, height: 1.5),
            ),
            const SizedBox(height: 8),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryGreen,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(vertical: 16),
                elevation: 0,
              ),
              child: const Text(
                "Awesome!",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.donation['title'] ?? 'Item';
    final distance =
        (double.tryParse(widget.donation['distance']?.toString() ?? '0.5') ??
                0.5)
            .toStringAsFixed(1);
    final category = (widget.donation['category'] ?? 'Others')
        .toString()
        .toUpperCase();
    final images = widget.donation['images'] as List?;
    final imageUrl = (images != null && images.isNotEmpty) ? images[0] : '';
    
    final rating = (widget.donation['userRating'] ?? 
                    widget.donation['donorRating'] ?? 
                    widget.donation['averageRating'] ?? 
                    0.0).toString();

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
              child: const Icon(Icons.arrow_back, color: Colors.black, size: 20),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Confirm Reservation',
              style: TextStyle(
                color: Color(0xFF1A1C1E),
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Review details before completing',
              style: TextStyle(
                color: Colors.blueGrey.shade400,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: Colors.black.withOpacity(0.05), height: 1),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildItemCard(imageUrl, title, distance, category, rating),
                  const SizedBox(height: 32),
                  const Text(
                    "PAYMENT SUMMARY",
                    style: TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildPaymentSummaryCard(),
                  const SizedBox(height: 32),
                  const Text(
                    "PICKUP METHOD",
                    style: TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "After reservation, you'll receive the donor's full address.",
                    style: TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildPickupOption(
                    id: 'self',
                    title: 'Self Pickup',
                    subtitle: 'You coordinate the pickup directly with the donor. Free of extra charge.',
                    isSelected: _pickupMethod == 'self',
                    icon: Icons.accessibility_new_rounded,
                    tagText: 'Recommended',
                    tagColor: const Color(0xFFE6F4EA),
                    tagTextColor: const Color(0xFF2D8C50),
                  ),
                  if (category != 'BLOOD') ...[
                    const SizedBox(height: 12),
                    _buildPickupOption(
                      id: 'third_party',
                      title: 'Third-Party Delivery',
                      subtitle: 'Use services like Porter or Dunzo. Extra delivery fees apply at checkout.',
                      isSelected: _pickupMethod == 'third_party',
                      icon: Icons.local_shipping_outlined,
                      tagText: 'Extra fees',
                      tagColor: const Color(0xFFFFF3E0),
                      tagTextColor: const Color(0xFFE65100),
                    ),
                  ],
                ],
              ),
            ),
          ),
          _buildBottomSection(category),
        ],
      ),
    );
  }

  Widget _buildItemCard(
    String imageUrl,
    String title,
    dynamic distance,
    String category,
    String rating,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: imageUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: imageUrl,
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    memCacheWidth: 160,
                  )
                : Container(
                    width: 72,
                    height: 72,
                    color: const Color(0xFFF4F6F4),
                    child: const Icon(Icons.image_outlined, color: Colors.grey),
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE6F4EA),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.bolt, color: Color(0xFF2D8C50), size: 12),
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
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF275C42),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        "FREE",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Color(0xFF1A1C1E),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.near_me_outlined, size: 14, color: Color(0xFF2D8C50)),
                    const SizedBox(width: 4),
                    Text(
                      "$distance km away",
                      style: const TextStyle(
                        color: Color(0xFF6B7280),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(width: 3, height: 3, decoration: const BoxDecoration(color: Color(0xFFD1D5DB), shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    const Icon(Icons.star, size: 14, color: Color(0xFFF59E0B)),
                    const SizedBox(width: 4),
                    Text(
                      rating,
                      style: const TextStyle(
                        color: Color(0xFF6B7280),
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
    );
  }

  Widget _buildPaymentSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFF275C42),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.shield_outlined, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      "Platform Fee",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: Color(0xFF1A1C1E),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      "Secure reservation service",
                      style: TextStyle(
                        color: Color(0xFF6B7280),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF275C42),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  "₹ 9",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF4FBF6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE6F4EA)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Icon(Icons.info_outline, color: Color(0xFF2D8C50), size: 18),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "This small fee keeps the platform running and ensures your item is reserved securely.",
                    style: TextStyle(
                      color: Color(0xFF2D8C50),
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPickupOption({
    required String id,
    required String title,
    required String subtitle,
    required bool isSelected,
    required IconData icon,
    required String tagText,
    required Color tagColor,
    required Color tagTextColor,
  }) {
    return InkWell(
      onTap: () => setState(() => _pickupMethod = id),
      borderRadius: BorderRadius.circular(28),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF4FBF6) : Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: isSelected ? const Color(0xFF2D8C50) : Colors.black.withOpacity(0.05),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            if (!isSelected)
              BoxShadow(
                color: Colors.black.withOpacity(0.02),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF275C42) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: isSelected ? Colors.white : const Color(0xFF6B7280), size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Color(0xFF1A1C1E),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: tagColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          tagText,
                          style: TextStyle(
                            color: tagTextColor,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: isSelected ? const Color(0xFF4B5563) : const Color(0xFF6B7280),
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Padding(
              padding: const EdgeInsets.only(top: 12.0),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? const Color(0xFF275C42) : Colors.grey.shade300,
                    width: isSelected ? 6 : 2,
                  ),
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomSection(String category) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.black.withOpacity(0.05))),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Total Payment",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF6B7280),
                  ),
                ),
                const Text(
                  "₹ 9.00",
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A1C1E),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 60,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF275C42),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: _isLoading ? null : _processPayment,
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 3,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.shield_outlined, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            category == 'BLOOD' ? "Confirm Opt In" : "Complete Reservation",
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
