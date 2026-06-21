// lib/widgets/ListView/pending_blood_request_card.dart
// Card for admin to review pending blood requests

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:photo_view/photo_view.dart';
import '../../services/user_doc_cache.dart';

class PendingBloodRequestCard extends StatefulWidget {
  final String donationId;
  final Map<String, dynamic> data;
  final VoidCallback? onActionCompleted;

  const PendingBloodRequestCard({
    super.key,
    required this.donationId,
    required this.data,
    this.onActionCompleted,
  });

  @override
  State<PendingBloodRequestCard> createState() =>
      _PendingBloodRequestCardState();
}

class _PendingBloodRequestCardState extends State<PendingBloodRequestCard> {
  bool _isProcessing = false;
  bool _showProofDocument = false;

  @override
  Widget build(BuildContext context) {
    // Extract data safely
    final bloodType =
        widget.data['blood_type'] ?? widget.data['bloodType'] ?? 'Unknown';
    final hospitalName =
        widget.data['hospital_name'] ??
        widget.data['hospitalName'] ??
        'Unknown';
    final urgency = (widget.data['urgency'] ?? 'standard').toString().toLowerCase();
    final trustScore =
        widget.data['trust_score'] ?? widget.data['trustScore'] ?? 50;
    final userId = widget.data['donorId'] ??
        widget.data['donor_id'] ??
        widget.data['userId'] ??
        widget.data['user_id'] ??
        '';
    final unitsNeeded =
        widget.data['units_needed'] ?? widget.data['unitsNeeded'] ?? 1;
    final hospitalContact =
        widget.data['hospital_contact'] ??
        widget.data['hospitalContact'] ??
        'N/A';
    final hospitalAddress =
        widget.data['hospital_address'] ?? widget.data['hospitalAddress'] ?? '';
    final description =
        widget.data['description'] ?? widget.data['title'] ?? '';
    // Look for proof URL in multiple fields for robustness
    final images = widget.data['images'] as List?;
    final proofUrlFromImages = (images != null && images.isNotEmpty) ? images[0].toString() : '';
    final proofUrl = (widget.data['proof_document'] ?? 
                     widget.data['proofDocument'] ?? 
                     proofUrlFromImages).toString();
    
    final createdAt = widget.data['created_at'] ?? widget.data['createdAt'];

    final isCritical = urgency.toString().toLowerCase() == 'critical';
    final isAutoEligible = trustScore >= 60;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isCritical ? Colors.red.shade200 : Colors.grey.shade200,
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with blood type and urgency
            _buildHeader(
              bloodType,
              urgency,
              trustScore,
              isCritical,
              isAutoEligible,
            ),

            const Divider(height: 24),

            // Hospital info
            _buildHospitalInfo(hospitalName, hospitalContact, hospitalAddress),

            const SizedBox(height: 12),

            // Description
            if (description.isNotEmpty) ...[
              _buildSectionTitle('Patient Details'),
              Text(
                description,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 14),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
            ],

            // Proof document section
            _buildProofDocumentSection(proofUrl),

            // Metadata
            _buildMetadata(unitsNeeded, createdAt, userId),

            const SizedBox(height: 16),

            // Action buttons
            _buildActionButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    String bloodType,
    String urgency,
    int trustScore,
    bool isCritical,
    bool isAutoEligible,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Blood type badge
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: isCritical ? Colors.red.shade100 : Colors.blue.shade100,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCritical ? Colors.red.shade300 : Colors.blue.shade300,
              width: 2,
            ),
          ),
          child: Center(
            child: Text(
              bloodType,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: isCritical ? Colors.red.shade700 : Colors.blue.shade700,
              ),
            ),
          ),
        ),

        const SizedBox(width: 16),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Badge Wrap
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isCritical ? Colors.red : Colors.orange,
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: [
                        BoxShadow(
                          color: (isCritical ? Colors.red : Colors.orange)
                              .withOpacity(0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      urgency.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isAutoEligible
                          ? Colors.green.shade50
                          : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isAutoEligible
                            ? Colors.green.shade200
                            : Colors.orange.shade200,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_user,
                          size: 12,
                          color: isAutoEligible
                              ? Colors.green.shade700
                              : Colors.orange.shade700,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Trust: $trustScore',
                          style: TextStyle(
                            color: isAutoEligible
                                ? Colors.green.shade700
                                : Colors.orange.shade700,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Status Detail
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isAutoEligible
                      ? Colors.green.withOpacity(0.05)
                      : Colors.orange.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  isAutoEligible
                      ? '✅ AUTO-APPROVAL ELIGIBLE'
                      : '⚠️ MANUAL REVIEW REQUIRED',
                  style: TextStyle(
                    color: isAutoEligible
                        ? Colors.green.shade800
                        : Colors.orange.shade800,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHospitalInfo(
    String hospitalName,
    String contact,
    String address,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Hospital'),
        Row(
          children: [
            Icon(Icons.local_hospital, size: 16, color: Colors.grey.shade600),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hospitalName,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.phone, size: 16, color: Colors.grey.shade600),
            const SizedBox(width: 8),
            Text(
              contact,
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
          ],
        ),
        if (address.isNotEmpty) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.location_on, size: 16, color: Colors.grey.shade600),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  address,
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildProofDocumentSection(String proofUrl) {
    if (proofUrl.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.red.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '⚠️ No proof document uploaded',
                style: TextStyle(color: Colors.red.shade700, fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Proof Document'),
        if (_showProofDocument)
          _buildProofViewer(proofUrl)
        else
          InkWell(
            onTap: () => setState(() => _showProofDocument = true),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.visibility, size: 16, color: Colors.blue.shade700),
                  const SizedBox(width: 8),
                  Text(
                    'View Proof Document',
                    style: TextStyle(
                      color: Colors.blue.shade700,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildProofViewer(String proofUrl) {
    // Better PDF detection: check if .pdf appears in the path before query parameters
    final uri = Uri.tryParse(proofUrl);
    final isPdf = uri?.path.toLowerCase().endsWith('.pdf') ?? false;

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          // Header with close button
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(8),
                topRight: Radius.circular(8),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isPdf ? 'PDF Document' : 'Image',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => setState(() => _showProofDocument = false),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),

          // Document viewer
          Container(
            constraints: const BoxConstraints(maxHeight: 300),
            child: isPdf
                ? _buildPdfViewer(proofUrl)
                : _buildImageViewer(proofUrl),
          ),
        ],
      ),
    );
  }

  Widget _buildImageViewer(String imageUrl) {
    return GestureDetector(
      onTap: () => _showZoomableImage(imageUrl),
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(8),
          bottomRight: Radius.circular(8),
        ),
        child: CachedNetworkImage(
          imageUrl: imageUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          placeholder: (context, url) => Container(
            height: 200,
            color: Colors.grey.shade100,
            child: const Center(child: CircularProgressIndicator()),
          ),
          errorWidget: (context, url, error) => Container(
            height: 200,
            color: Colors.grey.shade200,
            child: const Center(child: Text('Failed to load image')),
          ),
        ),
      ),
    );
  }

  void _showZoomableImage(String imageUrl) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            PhotoView(
              imageProvider: CachedNetworkImageProvider(imageUrl),
              backgroundDecoration: const BoxDecoration(color: Colors.black87),
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 2.0,
            ),
            Positioned(
              top: 40,
              right: 20,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPdfViewer(String pdfUrl) {
    return Container(
      height: 200,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.picture_as_pdf, size: 64, color: Colors.red.shade300),
          const SizedBox(height: 16),
          Text('PDF Document', style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: () => _openUrl(pdfUrl),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Open PDF'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade100,
              foregroundColor: Colors.red.shade900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetadata(int unitsNeeded, dynamic createdAt, String userId) {
    String timeAgo = 'Unknown';
    if (createdAt != null) {
      DateTime dateTime;
      if (createdAt is Timestamp) {
        dateTime = createdAt.toDate();
      } else if (createdAt is Map) {
        final seconds = createdAt['_seconds'] ?? createdAt['seconds'] ?? 0;
        dateTime = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
      } else if (createdAt is int) {
        dateTime = DateTime.fromMillisecondsSinceEpoch(
          createdAt < 10000000000 ? createdAt * 1000 : createdAt,
        );
      } else if (createdAt is String) {
        dateTime = DateTime.tryParse(createdAt) ?? DateTime.now();
      } else {
        dateTime = DateTime.now();
      }

      final difference = DateTime.now().difference(dateTime);
      if (difference.inHours < 1) {
        timeAgo = '${difference.inMinutes}m ago';
      } else if (difference.inDays < 1) {
        timeAgo = '${difference.inHours}h ago';
      } else {
        timeAgo = '${difference.inDays}d ago';
      }
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildMetaItem(Icons.water_drop, '$unitsNeeded units'),
          _buildMetaItem(Icons.access_time, timeAgo),
          FutureBuilder<DocumentSnapshot?>(
            future: UserDocCache.get(userId),
            builder: (context, snapshot) {
              String displayName = userId.isEmpty
                  ? 'User'
                  : 'User: ${userId.substring(0, userId.length > 5 ? 5 : userId.length)}...';
              
              if (snapshot.hasData && snapshot.data != null && snapshot.data!.exists) {
                final userData = snapshot.data!.data() as Map<String, dynamic>?;
                final name = userData?['name'];
                if (name != null && name.toString().isNotEmpty) {
                  displayName = name.toString();
                }
              }
              
              return _buildMetaItem(
                Icons.person,
                displayName,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMetaItem(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Colors.grey.shade600),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.grey.shade600,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: _isProcessing ? null : () => _approveRequest(),
            icon: _isProcessing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle, size: 20),
            label: const Text('APPROVE'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade600,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _isProcessing ? null : () => _showRejectDialog(),
            icon: const Icon(Icons.cancel, size: 20),
            label: const Text('REJECT'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              side: BorderSide(color: Colors.red.shade600, width: 2),
              foregroundColor: Colors.red.shade600,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _approveRequest() async {
    setState(() => _isProcessing = true);

    try {
      // Call Firebase Function
      final callable = FirebaseFunctions.instanceFor(region: 'asia-southeast1').httpsCallable(
        'approveBloodRequest',
      );
      final result = await callable.call({
        'donationId': widget.donationId,
        'approved': true,
      });

      final donorsNotified = result.data['donorsNotified'] ?? 0;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Approved! $donorsNotified donors notified'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );

        // Call callback if provided
        widget.onActionCompleted?.call();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _showRejectDialog() async {
    final reasonController = TextEditingController();
    try {
      await _showRejectDialogInternal(reasonController);
    } finally {
      reasonController.dispose();
    }
  }

  Future<void> _showRejectDialogInternal(
    TextEditingController reasonController,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject Blood Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Please provide a rejection reason:'),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                hintText:
                    'e.g., Invalid proof document, insufficient information',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('REJECT'),
          ),
        ],
      ),
    );

    if (confirmed == true && reasonController.text.trim().isNotEmpty) {
      setState(() => _isProcessing = true);

      try {
        // Call Firebase Function
        final callable = FirebaseFunctions.instanceFor(region: 'asia-southeast1').httpsCallable(
          'approveBloodRequest',
        );
        await callable.call({
          'donationId': widget.donationId,
          'approved': false,
          'reason': reasonController.text.trim(),
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('❌ Request rejected'),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 3),
            ),
          );

          // Call callback if provided
          widget.onActionCompleted?.call();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessing = false);
        }
      }
    }
  }

  void _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('❌ Could not open document link')),
        );
      }
    }
  }
}
