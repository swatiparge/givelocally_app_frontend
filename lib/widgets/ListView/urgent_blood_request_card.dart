// lib/widgets/ListView/urgent_blood_request_card.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../routes/app_router.dart';
import '../../services/user_doc_cache.dart';

class UrgentBloodRequestCard extends StatelessWidget {
  final Map<String, dynamic> donation;
  final bool isPostedByMe;

  const UrgentBloodRequestCard({
    super.key,
    required this.donation,
    this.isPostedByMe = false,
  });

  String _getExpiryLabel(Map<String, dynamic>? pickupWindow) {
    if (pickupWindow == null || pickupWindow['end_date'] == null) return "Urgent";

    final endData = pickupWindow['end_date'];
    int endSeconds = 0;
    if (endData is Map) {
      endSeconds = endData['_seconds'] as int;
    } else if (endData is Timestamp) {
      endSeconds = endData.seconds;
    } else if (endData is int) {
      endSeconds = endData;
    }

    if (endSeconds == 0) return "Urgent";

    final endTime = DateTime.fromMillisecondsSinceEpoch(endSeconds * 1000);
    final now = DateTime.now();
    final difference = endTime.difference(now);

    if (difference.isNegative) return "Expired";
    if (difference.inHours > 0) return "Expires in ${difference.inHours}h";
    return "Expires in ${difference.inMinutes}m";
  }

  String _formatDistance(dynamic value) {
    if (value == null) return "";
    if (value is num) {
      if (value < 1) return "${(value * 1000).toInt()}m";
      return "${value.toStringAsFixed(1)}km";
    }
    final numValue = double.tryParse(value.toString());
    if (numValue != null) {
      if (numValue < 1) return "${(numValue * 1000).toInt()}m";
      return "${numValue.toStringAsFixed(1)}km";
    }
    return "";
  }

  @override
  Widget build(BuildContext context) {
    final bloodType = donation['blood_group'] ?? donation['blood_type'] ?? 'Unknown';
    final hospitalName = donation['hospital_name'] ?? 'Local Hospital';
    final urgency = donation['urgency'] ?? 'standard';
    final isCritical = urgency == 'critical';
    final distance = _formatDistance(donation['distance']);
    final userName = donation['username'] ?? donation['userName'] ?? donation['donorName'] ?? donation['name'] ?? "Donor";
    final pickupWindow = donation['pickup_window'] as Map<String, dynamic>?;

    return Container(
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left Border Indicator
            Container(
              width: 3,
              color: isCritical ? Colors.red.shade600 : Colors.blue.shade600,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Row: Status & Expiry
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isCritical ? Colors.red.shade50 : Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isCritical ? "URGENT" : "BLOOD REQUEST",
                            style: TextStyle(
                              color: isCritical ? Colors.red.shade700 : Colors.blue.shade700,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isCritical ? Colors.red.shade50 : Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _getExpiryLabel(pickupWindow),
                            style: TextStyle(
                              color: isCritical ? Colors.red.shade700 : Colors.blue.shade700,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Title
                    Text(
                      "$bloodType Blood Needed Immediately",
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1A1C1E),
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Hospital Info
                    Text(
                      "$hospitalName • $distance away",
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    // Footer Row: Requester & Button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: _buildRequesterInfo(
                            donation['donorId'] ??
                                donation['donor_id'] ??
                                donation['userId'] ??
                                donation['user_id'] ??
                                '',
                            userName,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (!isPostedByMe)
                          ElevatedButton(
                            onPressed: () => context.goToDonationDetail(donation),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isCritical ? Colors.red.shade600 : Colors.blue.shade600,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              minimumSize: const Size(0, 28),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(
                              "Donate",
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 11,
                              ),
                            ),
                          ),
                      ],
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

  Widget _buildRequesterInfo(String userId, String fallbackName) {
    return FutureBuilder<DocumentSnapshot?>(
      future: UserDocCache.get(userId),
      builder: (context, snapshot) {
        String displayName = fallbackName;

        if (snapshot.hasData && snapshot.data != null && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>?;
          final name = data?['name'] ??
              data?['userName'] ??
              data?['username'] ??
              data?['displayName'] ??
              data?['display_name'];
          if (name != null && name.toString().trim().isNotEmpty) {
            displayName = name.toString();
          }
        }

        return Text(
          isPostedByMe ? "Req. by You" : "Req. by $displayName",
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Color(0xFF555555),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}
