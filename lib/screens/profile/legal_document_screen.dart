import 'package:flutter/material.dart';
import 'package:givelocally_app/utils/constants.dart';

class LegalDocumentScreen extends StatelessWidget {
  final String title;
  final String content;

  const LegalDocumentScreen({
    super.key,
    required this.title,
    required this.content,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(title, style: const TextStyle(color: AppColors.textPrimay)),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textPrimay),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          content,
          style: const TextStyle(
            fontSize: 16,
            height: 1.6,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
