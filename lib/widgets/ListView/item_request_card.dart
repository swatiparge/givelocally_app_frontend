// lib/widgets/ListView/item_request_card.dart

import 'package:flutter/material.dart';

class ItemRequestCard extends StatelessWidget {
  final String title;
  final String category;
  final String distance;
  final String requesterName;
  final VoidCallback? onTap;

  const ItemRequestCard({
    super.key,
    required this.title,
    required this.category,
    required this.distance,
    required this.requesterName,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color iconColor;
    Color bgColor;
    IconData icon;

    final cat = category.toLowerCase();
    if (cat.contains('food')) {
      iconColor = Colors.orange;
      bgColor = const Color(0xFFFFF8E1);
      icon = Icons.restaurant;
    } else if (cat.contains('blood')) {
      iconColor = Colors.red;
      bgColor = const Color(0xFFFFEBEE);
      icon = Icons.bloodtype;
    } else if (cat.contains('book') || cat.contains('stationery')) {
      iconColor = Colors.green;
      bgColor = const Color(0xFFE8F5E9);
      icon = Icons.menu_book;
    } else if (cat.contains('appliance') || cat.contains('electronics')) {
      iconColor = Colors.indigo;
      bgColor = const Color(0xFFE8EAF6);
      icon = Icons.electrical_services;
    } else {
      iconColor = Colors.blue;
      bgColor = const Color(0xFFE3F2FD);
      icon = Icons.inventory_2;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 220,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header Row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Icon Box
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: iconColor, size: 18),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          "REQUEST",
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: Color(0xFF111827),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Info Row
            Row(
              children: [
                Icon(Icons.location_on, size: 12, color: Colors.grey.shade400),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    distance.trim().isEmpty ? category : "$category • $distance away",
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 10),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Footer Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 8,
                      backgroundColor: Colors.grey.shade200,
                      child: Icon(Icons.person, size: 10, color: Colors.grey.shade500),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      requesterName,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                Text(
                  "Help Out",
                  style: TextStyle(
                    color: iconColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
