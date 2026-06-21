import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:razorpay_auth_capture/razorpay_auth_capture.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../models/event_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/events_provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class RsvpPaymentScreen extends ConsumerStatefulWidget {
  final EventModel event;

  const RsvpPaymentScreen({super.key, required this.event});

  @override
  ConsumerState<RsvpPaymentScreen> createState() => _RsvpPaymentScreenState();
}

class _RsvpPaymentScreenState extends ConsumerState<RsvpPaymentScreen> {
  late Razorpay _razorpay;
  late PaymentService _paymentService;
  bool _isLoading = false;

  static const Color _green = Color(0xFF22C55E);
  static const Color _darkGreen = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);
  static const Color _surface = Color(0xFFF8FAFB);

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
        amount: 900, // ₹9 in paise
        merchantName: 'GiveLocally',
      ),
    );
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  // ── Payment callbacks ──────────────────────────────────────────────────────

  void _handlePaymentSuccess(PaymentSuccessResponse response) async {
    final user = ref.read(userModelProvider).valueOrNull;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('events')
          .doc(widget.event.id)
          .collection('rsvps')
          .doc(user.uid)
          .set({
        'user_id': user.uid,
        'user_name': user.name ?? 'User',
        'user_phone': user.phone,
        'payment_id': response.paymentId,
        'order_id': response.orderId,
        'fee_amount': 9,
        'status': 'going',
        'payment_status': 'captured',
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      });

      // 2. Increment RSVP count on the event document
      await FirebaseFirestore.instance
          .collection('events')
          .doc(widget.event.id)
          .update({'rsvp_count': FieldValue.increment(1)});

      // 3. Optimistically update local state
      final updated = widget.event.copyWith(
        rsvpCount: widget.event.rsvpCount + 1,
        myRsvpStatus: 'going',
      );
      ref.read(eventDetailProvider(widget.event.id).notifier).updateEventLocally(updated);

      // 4. Show in-app local notification
      await _showConfirmationNotification();

      if (mounted) {
        setState(() => _isLoading = false);
        _showSuccessSheet();
      }
    } catch (e) {
      debugPrint('RSVP: Error writing Firestore record: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        _showError('RSVP confirmed but could not save record. Please contact support.');
      }
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    if (!mounted) return;
    setState(() => _isLoading = false);
    _showError(response.message ?? 'Payment failed. Please try again.');
  }

  void _handleExternalWallet(ExternalWalletResponse response) {}

  // ── Payment initiation ─────────────────────────────────────────────────────

  Future<void> _processPayment() async {
    setState(() => _isLoading = true);
    final user = ref.read(userModelProvider).valueOrNull;

    if (user == null) {
      _showError('Please log in to RSVP.');
      setState(() => _isLoading = false);
      return;
    }

    try {
      // Generate unique idempotency key for this RSVP attempt
      final String idempotencyKey = '${user.uid}_${widget.event.id}_${DateTime.now().millisecondsSinceEpoch}';

      await _paymentService.rsvpEvent(
        eventId: widget.event.id,
        idempotencyKey: idempotencyKey,
        onSuccess: (orderId, dynamicKey) {
          final options = {
            'key': dynamicKey,
            'amount': 900,
            'name': 'GiveLocally',
            'order_id': orderId,
            'description': 'RSVP Fee — ${widget.event.title}',
            'prefill': {
              'contact': user.phone,
              'email': user.email ?? '${user.phone}@givelocally.app',
            },
            'theme': {'color': '#22C55E'},
          };
          _razorpay.open(options);
        },
        onError: (err) {
          setState(() => _isLoading = false);
          _showError(err);
        },
      );
    } catch (e) {
      setState(() => _isLoading = false);
      _showError('Could not initiate RSVP. Please try again.');
    }
  }

  // ── Notification ───────────────────────────────────────────────────────────

  Future<void> _showConfirmationNotification() async {
    final plugin = FlutterLocalNotificationsPlugin();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await plugin.initialize(initSettings);

    const androidDetails = AndroidNotificationDetails(
      'rsvp_channel',
      'Event RSVPs',
      channelDescription: 'Confirmation notifications for event RSVPs',
      importance: Importance.high,
      priority: Priority.high,
    );
    const details = NotificationDetails(android: androidDetails);

    final dateStr = widget.event.startAt != null
        ? DateFormat('MMM d, yyyy').format(widget.event.startAt!)
        : 'the upcoming date';

    await plugin.show(
      widget.event.id.hashCode,
      '🎉 You\'re going to ${widget.event.title}!',
      'See you on $dateStr. Bring a friend and support the cause!',
      details,
    );
  }

  // ── UI helpers ─────────────────────────────────────────────────────────────

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: Colors.redAccent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
    ));
  }

  void _showSuccessSheet() {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _green.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle, color: _green, size: 64),
            ),
            const SizedBox(height: 20),
            const Text(
              'You\'re In! 🎉',
              style: TextStyle(
                  fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.5),
            ),
            const SizedBox(height: 12),
            Text(
              'Your RSVP for "${widget.event.title}" is confirmed.\nBring a friend and support the cause!',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Colors.grey.shade600, height: 1.5, fontSize: 15),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                onPressed: () {
                  Navigator.of(ctx).pop(); // dismiss sheet
                  Navigator.of(context).pop(); // close RSVP screen
                },
                child: const Text('Awesome!',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final dateStr = event.startAt != null
        ? DateFormat('EEE, MMM d • h:mm a').format(event.startAt!)
        : 'Date TBA';

    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Confirm RSVP',
          style: TextStyle(
              color: Colors.black, fontWeight: FontWeight.w900, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Event card ──────────────────────────────────────────
                  _buildEventCard(event, dateStr),
                  const SizedBox(height: 24),

                  // ── Anti-spam + community note ──────────────────────────
                  _buildDisclaimerCard(),
                  const SizedBox(height: 24),

                  // ── Payment summary ─────────────────────────────────────
                  _buildPaymentSummaryCard(),
                ],
              ),
            ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }

  Widget _buildEventCard(EventModel event, String dateStr) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4))
        ],
      ),
      child: Row(
        children: [
          // Thumbnail / icon
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: event.coverImageUrl != null && event.coverImageUrl!.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: event.coverImageUrl!,
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    memCacheWidth: 144,
                  )
                : Container(
                    width: 72,
                    height: 72,
                    color: _green.withOpacity(0.1),
                    child: const Icon(Icons.event, color: _green, size: 32),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: Color(0xFF1A1C1E))),
                const SizedBox(height: 5),
                Row(children: [
                  const Icon(Icons.calendar_today, size: 13, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                      child: Text(dateStr,
                          style: TextStyle(
                              color: Colors.grey.shade600, fontSize: 12))),
                ]),
                const SizedBox(height: 3),
                Row(children: [
                  const Icon(Icons.location_on, size: 13, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                      child: Text(event.location.name.isNotEmpty
                          ? event.location.name
                          : event.location.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.grey.shade600, fontSize: 12))),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisclaimerCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _amber.withOpacity(0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _amber.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('🔒', style: TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            const Text('Why do we collect ₹9?',
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: Color(0xFF92400E))),
          ]),
          const SizedBox(height: 10),
          Text(
            'This small promise fee ensures only serious attendees join, keeping our community events spam-free. The fee is non-refundable and directly supports GiveLocally\'s social mission.',
            style: TextStyle(
                color: Colors.brown.shade700, height: 1.5, fontSize: 13.5),
          ),
          const SizedBox(height: 16),
          Row(children: [
            const Text('🤝', style: TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            const Text('Bring a Friend!',
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: Color(0xFF166534))),
          ]),
          const SizedBox(height: 8),
          Text(
            'Everyone is welcome — spread the word and support this social cause together. No extra charge for bringing friends.',
            style: TextStyle(
                color: Colors.green.shade800, height: 1.5, fontSize: 13.5),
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
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 12,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PAYMENT SUMMARY',
              style: TextStyle(
                  color: Colors.blueGrey,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('RSVP Promise Fee',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: Color(0xFF1A1C1E))),
                const SizedBox(height: 2),
                Text('Non-refundable commitment fee',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
              ]),
              Text('₹9',
                  style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: _darkGreen)),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total',
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: Colors.black)),
              Text('₹9.00',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: _darkGreen)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 16,
              offset: const Offset(0, -6))
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              height: 58,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _isLoading ? null : _processPayment,
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 3))
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.shield_outlined, size: 20),
                          SizedBox(width: 10),
                          Text('Pay ₹9 & Confirm RSVP',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w900)),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.lock_outline, size: 13, color: Colors.grey.shade400),
              const SizedBox(width: 4),
              Text('Secured by Razorpay',
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
            ]),
          ],
        ),
      ),
    );
  }
}
