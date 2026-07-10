import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../services/api_service.dart';
import '../../providers/auth_provider.dart';
import '../chat/chat_screen.dart';

final _apiServiceProvider = Provider<ApiService>((ref) => ApiService());

final transactionDataProvider =
    FutureProvider.family<Map<String, dynamic>?, String>((
      ref,
      transactionId,
    ) async {
      if (transactionId.isEmpty) return null;
      try {
        // Directly fetch from Firestore
        final doc = await FirebaseFirestore.instance
            .collection('transactions')
            .doc(transactionId)
            .get();
        if (doc.exists) {
          final data = doc.data()!;
          // Convert Timestamps to Maps for consistency
          return data.map((key, value) => MapEntry(key, value));
        }
        return null;
      } catch (e) {
        debugPrint('Error fetching transaction: $e');
        return null;
      }
    });

final transactionByDonationProvider =
    FutureProvider.family<Map<String, dynamic>?, String>((
      ref,
      donationId,
    ) async {
      if (donationId.isEmpty) return null;
      try {
        debugPrint('=== TRANSACTION QUERY DEBUG ===');
        debugPrint('Querying transaction for donationId: $donationId');

        // Try to query by donationId
        var snapshot = await FirebaseFirestore.instance
            .collection('transactions')
            .where('donationId', isEqualTo: donationId)
            .limit(10)
            .get();

        debugPrint('Query returned ${snapshot.docs.length} docs');

        if (snapshot.docs.isEmpty) {
          debugPrint('No transaction found via query');
          return null;
        }

        final data = snapshot.docs.first.data();
        debugPrint('Found transaction:');
        debugPrint('  - pickup_code_expires: ${data['pickup_code_expires']}');
        debugPrint('  - expires_at: ${data['expires_at']}');
        return data.map((key, value) => MapEntry(key, value));
      } catch (e) {
        debugPrint('Error fetching transaction: $e');
        debugPrint('This is expected if Firestore rules block the query');
        debugPrint('Returning null - will use initial data instead');
        return null;
      }
    });

final donorDetailsProvider =
    FutureProvider.family<Map<String, dynamic>?, String>((ref, donorId) async {
      if (donorId.isEmpty) return null;
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(donorId)
            .get();
        return doc.data();
      } catch (e) {
        debugPrint("Error fetching donor details: $e");
        return null;
      }
    });

class PickupCodeScreen extends ConsumerWidget {
  final Map<String, dynamic> initialData;

  const PickupCodeScreen({super.key, required this.initialData});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    debugPrint("=== PICKUP_CODE_SCREEN BUILD ===");
    debugPrint("Initial data keys: ${initialData.keys.join(', ')}");
    debugPrint("Initial data donationId: ${initialData['donationId']}");
    debugPrint("Initial data id: ${initialData['id']}");

    final transactionId = _extractTransactionId(initialData);
    final donationId =
        initialData['donationId']?.toString() ??
        initialData['donation_id']?.toString() ??
        '';
    final donorId =
        initialData['donorId']?.toString() ??
        initialData['donor_id']?.toString() ??
        '';

    debugPrint("PICKUP_CODE_SCREEN: Extracted transactionId = $transactionId");
    debugPrint("PICKUP_CODE_SCREEN: Extracted donationId = $donationId");
    debugPrint("PICKUP_CODE_SCREEN: Extracted donorId = $donorId");

    // Fetch transaction data from Cloud Function
    final transactionAsync = transactionId.isNotEmpty
        ? ref.watch(transactionDataProvider(transactionId))
        : donationId.isNotEmpty
        ? ref.watch(transactionByDonationProvider(donationId))
        : AsyncValue.data(null);

    final donorAsync = ref.watch(donorDetailsProvider(donorId));

    return Scaffold(
      backgroundColor: const Color(0xFFF2F4F2),
      appBar: _buildAppBar(context, ref, initialData),
      body: transactionAsync.when(
        data: (transactionData) {
          debugPrint("PICKUP_CODE_SCREEN: transactionData = $transactionData");

          // Merge initialData with transactionData (transactionData has priority)
          final mergedData = {
            ...initialData,
            if (transactionData != null) ...transactionData,
          };

          debugPrint(
            "PICKUP_CODE_SCREEN: mergedData pickup_code = ${mergedData['pickup_code']}",
          );

          return _PickupCodeContent(
            data: mergedData,
            donorData: donorAsync.valueOrNull,
            isSyncing: false,
          );
        },
        loading: () => _PickupCodeContent(
          data: initialData,
          donorData: donorAsync.valueOrNull,
          isSyncing: true,
        ),
        error: (error, stack) {
          debugPrint("PICKUP_CODE_SCREEN: Error fetching transaction: $error");
          // Show content with initialData even on error
          return _PickupCodeContent(
            data: initialData,
            donorData: donorAsync.valueOrNull,
            isSyncing: false,
          );
        },
      ),
    );
  }

  String _extractTransactionId(Map<String, dynamic> data) {
    // Priority 1: Look for explicit transaction ID
    final explicitId =
        data['transactionId']?.toString() ??
        data['transaction_id']?.toString() ??
        data['documentId']?.toString();

    if (explicitId != null && explicitId.isNotEmpty) {
      debugPrint("Found explicit transaction ID: $explicitId");
      return explicitId;
    }

    // Priority 2: If we have donation data, we need to QUERY for the transaction
    final donationId =
        data['donationId']?.toString() ?? data['donation_id']?.toString();

    if (donationId != null && donationId.isNotEmpty) {
      debugPrint("Using donationId to query transaction: $donationId");
      return ''; // Will use donationId query instead
    }

    // Priority 3: Check if 'id' is actually a transaction ID pattern
    // Transaction IDs in Firebase are usually auto-generated with underscores
    final id = data['id']?.toString() ?? '';
    if (id.contains('_') || id.length > 20) {
      debugPrint("ID appears to be a transaction/document ID: $id");
      return id;
    }

    debugPrint("No valid transaction ID found");
    return '';
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> data,
  ) {
    final donationId =
        data['donationId']?.toString() ?? data['donation_id']?.toString();
    final title = data['donationTitle'] ?? data['title'] ?? "Item";

    // Try multiple image field names - check for 'images' array first
    String imageUrl = "";
    final imagesArray = data['images'] ?? data['donationImages'];
    if (imagesArray is List && imagesArray.isNotEmpty) {
      imageUrl = imagesArray[0]?.toString() ?? "";
    }
    if (imageUrl.isEmpty) {
      imageUrl =
          data['donationImage']?.toString() ?? data['image']?.toString() ?? "";
    }

    return AppBar(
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
            child: const Icon(Icons.close, color: Colors.black, size: 20),
          ),
        ),
      ),
      title: const Text(
        "Pickup Details",
        style: TextStyle(
          color: Colors.black,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
      ),
      actions: [
        if (donationId != null && donationId.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 20.0, top: 8, bottom: 8),
            child: InkWell(
              onTap: () => _navigateToChat(context, ref, donationId, title, imageUrl),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4F2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.chat_bubble_outline, color: Color(0xFF4B5563), size: 20),
              ),
            ),
          ),
      ],
      centerTitle: true,
    );
  }

  void _navigateToChat(
    BuildContext context,
    WidgetRef ref,
    String donationId,
    String title,
    String imageUrl,
  ) {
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

class _PickupCodeContent extends StatelessWidget {
  final Map<String, dynamic> data;
  final Map<String, dynamic>? donorData;
  final bool isSyncing;

  const _PickupCodeContent({
    required this.data,
    this.donorData,
    required this.isSyncing,
  });

  @override
  Widget build(BuildContext context) {
    final pickupCode = _extractPickupCode(data);
    final timeRemaining = _getTimeRemaining(data);
    final title = data['donationTitle'] ?? data['title'] ?? "Item";
    final category = data['category'] ?? "Item";

    // Try multiple image field names - check for 'images' array first
    String imageUrl = "";
    final imagesArray = data['images'] ?? data['donationImages'];
    if (imagesArray is List && imagesArray.isNotEmpty) {
      imageUrl = imagesArray[0]?.toString() ?? "";
    }
    if (imageUrl.isEmpty) {
      imageUrl =
          data['donationImage']?.toString() ?? data['image']?.toString() ?? "";
    }

    final address =
        data['pickupAddress'] ?? data['address'] ?? "Address in chat";
    final donorName =
        donorData?['name'] ??
        data['donor_name'] ??
        data['donorName'] ??
        "Donor";
    final donorPhoto =
        donorData?['profilePicture'] ??
        data['donor_image'] ??
        data['donorPhotoUrl'] ??
        "";
    final donationId =
        data['donationId']?.toString() ?? data['donation_id']?.toString();

    return SingleChildScrollView(
      child: Column(
        children: [
          _buildConfirmationHeader(),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                _PickupCodeCard(
                  pickupCode: pickupCode,
                  timeRemaining: timeRemaining,
                  isSyncing: isSyncing && pickupCode == null,
                  onCopy: () => _copyCode(context, pickupCode),
                  onShare: () => _shareDetails(context, title, pickupCode, address),
                ),
                const SizedBox(height: 24),
                _DonorCard(
                  donorName: donorName,
                  donorPhoto: donorPhoto,
                  address: address,
                  donationId: donationId,
                  itemName: title,
                  itemImage: imageUrl,
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmationHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: const BoxDecoration(
        color: Color(0xFFE6F4EA),
      ),
      child: Column(
        children: [
          const Text(
            "Reservation Confirmed!",
            style: TextStyle(
              fontSize: 22, 
              fontWeight: FontWeight.bold,
              color: Color(0xFF1A1C1E),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Show this code to the donor at pickup",
            style: TextStyle(
              color: Colors.blueGrey.shade600,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  String? _extractPickupCode(Map<String, dynamic> data) {
    if (kDebugMode) {
      debugPrint(
        "PICKUP_CODE: _extractPickupCode called with keys: ${data.keys.toList()}",
      );
    }

    final possibleFields = [
      'pickup_code',
      'pickup_otp',
      'pickupCode',
      'verification_code',
      'verificationCode',
      'code',
      'otp',
    ];

    for (final field in possibleFields) {
      final value = data[field];
      if (value != null) {
        final stringValue = value.toString();
        if (stringValue.isNotEmpty &&
            stringValue != '0' &&
            stringValue != 'null') {
          return stringValue;
        }
      }
    }

    return null;
  }

  String _getTimeRemaining(Map<String, dynamic> data) {
    debugPrint('PICKUP_CODE _getTimeRemaining called');
    debugPrint(' - All keys: ${data.keys.join(", ")}');
    debugPrint(' - pickup_code_expires: ${data['pickup_code_expires']}');
    debugPrint(' - expires_at: ${data['expires_at']}');
    debugPrint(' - authorization_expires: ${data['authorization_expires']}');

    // CRITICAL: ONLY use pickup_code_expires from transactions collection (24h)
    // DO NOT fall back to expires_at (30 days from donations) or other fields
    final expiresAt = data['pickup_code_expires'];

    if (expiresAt == null) {
      debugPrint(
        ' - pickup_code_expires not found, checking authorization_expires (24h)',
      );
      // Secondary fallback: authorization_expires (also 24h from transactions)
      final authExpires = data['authorization_expires'];
      if (authExpires != null) {
        debugPrint(' - Using authorization_expires fallback');
        return _calculateTimeRemaining(authExpires);
      }
      debugPrint(' - No valid expiry field found, returning default');
      return "23h 59m";
    }

    return _calculateTimeRemaining(expiresAt);
  }

  String _calculateTimeRemaining(dynamic expiresAt) {
    DateTime? expiry;
    if (expiresAt is Timestamp) {
      expiry = expiresAt.toDate();
      debugPrint(' - Expiry from Timestamp: $expiry');
    } else if (expiresAt is String) {
      expiry = DateTime.tryParse(expiresAt);
      debugPrint(' - Expiry from String: $expiry');
    } else if (expiresAt is Map && expiresAt['_seconds'] != null) {
      expiry = DateTime.fromMillisecondsSinceEpoch(
        expiresAt['_seconds'] * 1000,
      );
      debugPrint(' - Expiry from Map: $expiry');
    } else {
      debugPrint(' - Unknown expiry format: ${expiresAt.runtimeType}');
    }

    if (expiry == null) {
      debugPrint(' - Could not parse expiry, returning default');
      return "23h 59m";
    }

    final diff = expiry.difference(DateTime.now());
    debugPrint(' - Time difference: $diff');
    debugPrint(' - Hours: ${diff.inHours}, Minutes: ${diff.inMinutes % 60}');

    if (diff.isNegative) {
      debugPrint(' - Time is in the past, showing Expired');
      return "Expired";
    }

    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;
    final result = "${hours}h ${minutes}m";
    debugPrint(' - Final result: $result');
    return result;
  }

  void _copyCode(BuildContext context, String? code) {
    if (code == null || code.isEmpty) return;
    Clipboard.setData(ClipboardData(text: code));
    // ScaffoldMessenger.of(
    //   context,
    // ).showSnackBar(const SnackBar(content: Text("Code copied to clipboard")));
  }

  void _shareDetails(
    BuildContext context,
    String title,
    String? code,
    String address,
  ) {
    if (code == null || code.isEmpty) return;
    final text =
        "Hey! 👋 Could you grab this GiveLocally item for me?\n\n"
        "📦 Item: $title\n"
        "🔑 Pickup Code: $code\n"
        "📍 Location: $address\n\n"
        "Just show this code to the donor when you arrive. Thanks! 💚";
    Share.share(text, subject: 'GiveLocally Pickup Details');
  }
}

class _PickupCodeCard extends StatefulWidget {
  final String? pickupCode;
  final String timeRemaining;
  final bool isSyncing;
  final VoidCallback onCopy;
  final VoidCallback onShare;

  const _PickupCodeCard({
    required this.pickupCode,
    required this.timeRemaining,
    required this.isSyncing,
    required this.onCopy,
    required this.onShare,
  });

  @override
  State<_PickupCodeCard> createState() => _PickupCodeCardState();
}

class _PickupCodeCardState extends State<_PickupCodeCard> {
  bool _isCopied = false;

  void _handleCopy() {
    widget.onCopy();
    setState(() {
      _isCopied = true;
    });
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() {
          _isCopied = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    String codeToDisplay = "----";
    if (!widget.isSyncing && widget.pickupCode != null) {
      codeToDisplay = widget.pickupCode!;
    }
    
    // Ensure code is exactly 4 characters if we have a valid code, otherwise pad with '-'
    final digits = codeToDisplay.padRight(4, '-').substring(0, 4).split('');

    return Container(
      width: double.infinity,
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
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: const BoxDecoration(
              color: Color(0xFF1E4B33),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                topRight: Radius.circular(24),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.qr_code, color: Colors.white, size: 16),
                SizedBox(width: 8),
                Text(
                  "YOUR PICKUP CODE",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 1.5,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                if (widget.isSyncing)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: CircularProgressIndicator(color: Color(0xFF275C42)),
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: digits.map((digit) {
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        width: 56,
                        height: 72,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F4EA),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF2D8C50).withOpacity(0.3), width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          digit,
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1A1C1E),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.access_time,
                        size: 16,
                        color: Color(0xFFE65100),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        "Valid for: ${widget.timeRemaining}",
                        style: const TextStyle(
                          color: Color(0xFFE65100),
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: widget.pickupCode != null ? _handleCopy : null,
                        icon: _isCopied 
                          ? const Icon(Icons.done_all, size: 18, color: Color(0xFF2D8C50))
                          : const Icon(Icons.copy, size: 18, color: Color(0xFF1A1C1E)),
                        label: Text(
                          _isCopied ? "Copied!" : "Copy Code", 
                          style: TextStyle(
                            color: _isCopied ? const Color(0xFF2D8C50) : const Color(0xFF1A1C1E), 
                            fontWeight: FontWeight.bold, 
                            fontSize: 14
                          )
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor: _isCopied ? const Color(0xFFF2F9F2) : Colors.transparent,
                          side: BorderSide(color: _isCopied ? const Color(0xFF2D8C50).withOpacity(0.5) : Colors.grey.shade300),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: widget.pickupCode != null ? widget.onShare : null,
                        icon: const Icon(Icons.share, size: 18),
                        label: const Text("Share", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF275C42),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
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
    );
  }
}

class _DonorCard extends StatelessWidget {
  final String donorName;
  final String donorPhoto;
  final String address;
  final String? donationId;
  final String itemName;
  final String itemImage;

  const _DonorCard({
    required this.donorName,
    required this.donorPhoto,
    required this.address,
    this.donationId,
    required this.itemName,
    required this.itemImage,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFF275C42),
                  backgroundImage: donorPhoto.isNotEmpty
                      ? NetworkImage(donorPhoto)
                      : null,
                  child: donorPhoto.isEmpty
                      ? Text(
                          donorName.isNotEmpty ? donorName[0].toUpperCase() : 'D',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Pickup from",
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        donorName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Color(0xFF1A1C1E),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F1F1)),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F4F2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.location_on_outlined,
                    color: Color(0xFF2D8C50),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    address, 
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1C1E),
                    )
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F1F1)),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: itemImage.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: itemImage,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          memCacheWidth: 96,
                          errorWidget: (_, __, ___) => Container(
                            width: 48,
                            height: 48,
                            color: const Color(0xFFF2F4F2),
                            child: const Icon(Icons.inventory_2, size: 24, color: Colors.grey),
                          ),
                        )
                      : Container(
                          width: 48,
                          height: 48,
                          color: const Color(0xFFF2F4F2),
                          child: const Icon(Icons.inventory_2, size: 24, color: Colors.grey),
                        ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Item",
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        itemName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Color(0xFF1A1C1E),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
