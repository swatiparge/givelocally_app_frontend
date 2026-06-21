import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../providers/auth_provider.dart';
import 'package:razorpay_auth_capture/razorpay_auth_capture.dart';

class EventAttendeesScreen extends ConsumerStatefulWidget {
  final String eventId;

  const EventAttendeesScreen({super.key, required this.eventId});

  @override
  ConsumerState<EventAttendeesScreen> createState() => _EventAttendeesScreenState();
}

class _EventAttendeesScreenState extends ConsumerState<EventAttendeesScreen> {
  bool _isCheckingIn = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Attendees', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('events')
            .doc(widget.eventId)
            .collection('rsvps')
            .where('status', isEqualTo: 'going')
            .orderBy('created_at', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];

          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_outline, size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text('No attendees yet', style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              final userId = data['user_id'] ?? '';
              final userName = data['user_name'] ?? 'Unknown';
              final userPhone = data['user_phone'] ?? '';
              final paymentStatus = data['payment_status'] ?? 'pending';
              final isCheckedIn = data['checked_in'] == true;
              final rsvpedAt = (data['created_at'] as Timestamp?)?.toDate();

              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade100),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: const Color(0xFF22C55E).withOpacity(0.1),
                      child: Text(userName.isNotEmpty ? userName[0].toUpperCase() : '?', 
                          style: const TextStyle(color: Color(0xFF22C55E), fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(userName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(height: 2),
                          Text(userPhone, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                          if (rsvpedAt != null)
                            Text('RSVPed on ${DateFormat('MMM d, h:mm a').format(rsvpedAt)}', 
                                style: TextStyle(color: Colors.grey.shade400, fontSize: 10)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (isCheckedIn)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text('Checked In', style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 10)),
                          )
                        else
                          ElevatedButton(
                            onPressed: _isCheckingIn ? null : () => _checkIn(userId, userName),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF22C55E),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                              minimumSize: const Size(80, 32),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 0,
                            ),
                            child: const Text('Check In', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          paymentStatus.toUpperCase(),
                          style: TextStyle(
                            color: paymentStatus == 'captured' ? Colors.green : Colors.orange,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _checkIn(String userId, String userName) async {
    setState(() => _isCheckingIn = true);
    
    try {
      // Direct Firestore update for check-in
      await FirebaseFirestore.instance
          .collection('events')
          .doc(widget.eventId)
          .collection('rsvps')
          .doc(userId)
          .update({
        'checked_in': true,
        'checked_in_at': FieldValue.serverTimestamp(),
      });
            
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$userName checked in successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCheckingIn = false);
    }
  }
}
