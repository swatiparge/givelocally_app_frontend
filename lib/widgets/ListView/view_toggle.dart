// lib/widgets/home/view_toggle.dart

import 'package:flutter/material.dart';

class ViewToggle extends StatelessWidget {
  final bool isListView;
  final Function(bool) onChanged;

  const ViewToggle({super.key, required this.isListView, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8F5),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8E0), width: 1.5),
      ),
      child: Row(
        children: [
          _buildBtn("List View", Icons.list, isListView),
          _buildBtn("Map View", Icons.map_outlined, !isListView),
        ],
      ),
    );
  }

  Widget _buildBtn(String label, IconData icon, bool isActive) {
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(label == "List View"),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFF2E7D32) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: isActive ? Colors.white : Colors.grey.shade600,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: isActive ? Colors.white : Colors.grey.shade600,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}