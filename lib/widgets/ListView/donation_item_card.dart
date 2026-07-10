// lib/widgets/ListView/donation_item_card.dart

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DonationItemCard extends StatelessWidget {
  final String title;
  final String category;
  final String distance;
  final String donorName;
  final String imageUrl;
  final bool isPostedByMe;
  final bool isReserved;
  final VoidCallback? onTap;
  final dynamic createdAt;

  const DonationItemCard({
    super.key,
    required this.title,
    required this.category,
    required this.distance,
    required this.donorName,
    required this.imageUrl,
    this.isPostedByMe = false,
    this.isReserved = false,
    this.onTap,
    this.createdAt,
  });

  String _timeAgo() {
    if (createdAt == null) return '';
    DateTime dt;
    if (createdAt is Timestamp) {
      dt = (createdAt as Timestamp).toDate();
    } else if (createdAt is Map) {
      final s = createdAt['_seconds'] ?? createdAt['seconds'] ?? 0;
      dt = DateTime.fromMillisecondsSinceEpoch((s as int) * 1000);
    } else if (createdAt is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(
          createdAt < 10000000000 ? createdAt * 1000 : createdAt);
    } else if (createdAt is String) {
      dt = DateTime.tryParse(createdAt) ?? DateTime.now();
    } else {
      return '';
    }
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final bool hasRealImage =
        imageUrl.isNotEmpty &&
        imageUrl.startsWith('http') &&
        !imageUrl.contains('example.com');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Opacity(
        // Slightly dim reserved cards so available items stand out
        opacity: isReserved ? 0.72 : 1.0,
        child: Container(
          width: 200,
          margin: const EdgeInsets.only(right: 16),
          decoration: BoxDecoration(
            color: isReserved ? const Color(0xFFF5F5F5) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isReserved ? 0.03 : 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
            border: Border.all(
              color: isReserved ? Colors.grey.shade300 : Colors.grey.shade200,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Image Section ─────────────────────────────────────────
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    child: Container(
                      height: 120,
                      width: double.infinity,
                      color: Colors.grey.shade100,
                      child: hasRealImage
                          ? CachedNetworkImage(
                              imageUrl: imageUrl,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Container(
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                ),
                              ),
                              errorWidget: (context, url, error) =>
                                  _buildErrorPlaceholder(),
                            )
                          : _buildErrorPlaceholder(),
                    ),
                  ),

                  // ── "Free" badge (only when available) ───────────────
                  if (!isReserved)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          "Free",
                          style: TextStyle(
                            color: Colors.green,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                  // ── "Reserved" overlay stamp ─────────────────────────
                  // ── "Reserved" overlay stamp ─────────────────────────
                  if (isReserved)
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(16),
                        ),
                        child: Stack(
                          children: [
                            Container(color: Colors.black.withOpacity(0.15)),
                            Positioned(
                              top: 20,
                              right: -35,
                              child: Transform.rotate(
                                angle: 0.785398, // ~45 degrees
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  width: 140,
                                  color: const Color(0xFFE53935), // Red
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: const [
                                      Icon(Icons.lock_outline, size: 12, color: Colors.white),
                                      SizedBox(width: 4),
                                      Text(
                                        'RESERVED',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // ── "Posted by you" badge ────────────────────────────
                  if (isPostedByMe)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          "Posted by you",
                          style: TextStyle(
                            color: Colors.blue.shade700,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),

              // ── Info Section ──────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color:
                            isReserved ? Colors.grey.shade600 : Colors.black,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.near_me_outlined, size: 14, color: Colors.grey.shade400),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            distance.trim().isEmpty
                                ? category
                                : "$category • $distance",
                            style: TextStyle(
                                color: Colors.grey.shade500, fontSize: 13),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (_timeAgo().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        _timeAgo(),
                        style: TextStyle(
                          color: category.toLowerCase() == 'food'
                              ? Colors.orange.shade700
                              : Colors.grey.shade400,
                          fontSize: 11,
                          fontWeight: category.toLowerCase() == 'food'
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 10,
                          backgroundColor:
                              isReserved ? Colors.grey.shade300 : null,
                          child: Icon(
                            Icons.person,
                            size: 12,
                            color: isReserved ? Colors.grey.shade500 : null,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            isPostedByMe ? "You" : donorName,
                            style: TextStyle(
                              fontSize: 12,
                              color: isReserved
                                  ? Colors.grey.shade500
                                  : Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        // CTA: lock icon when reserved, "Request" when available
                        if (isReserved)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFEBEE), // very light red
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.red.shade200),
                            ),
                            child: Row(
                              children: const [
                                Icon(Icons.lock_outline, size: 12, color: Color(0xFFD32F2F)),
                                SizedBox(width: 4),
                                Text(
                                  "Reserved",
                                  style: TextStyle(
                                    color: Color(0xFFD32F2F),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (!isPostedByMe)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F5E9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              "Request",
                              style: TextStyle(
                                color: Color(0xFF2E7D32),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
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
      ),
    );
  }

  Widget _buildErrorPlaceholder() {
    final cat = category.toLowerCase();
    IconData icon;
    Color color;
    switch (cat) {
      case 'food': icon = Icons.restaurant; color = Colors.orange; break;
      case 'blood': icon = Icons.bloodtype; color = Colors.red; break;
      case 'clothes': icon = Icons.checkroom; color = Colors.teal; break;
      case 'toys_games': icon = Icons.toys; color = Colors.pink; break;
      case 'stationery': icon = Icons.book; color = Colors.purple; break;
      case 'appliances': icon = Icons.tv; color = Colors.blue; break;
      default: icon = Icons.inventory_2; color = Colors.grey;
    }
    return Container(
      color: color.withOpacity(0.07),
      child: Center(child: Icon(icon, color: color.withOpacity(0.35), size: 30)),
    );
  }
}
