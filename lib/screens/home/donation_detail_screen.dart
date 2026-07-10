import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../providers/auth_provider.dart';
import '../../routes/app_router.dart';
import '../chat/chat_screen.dart';
import '../profile/pickup_code_screen.dart';
import '../profile/complete_pickup_screen.dart';
import 'package:share_plus/share_plus.dart';

class DonationDetailScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> donation;
  const DonationDetailScreen({super.key, required this.donation});

  @override
  ConsumerState<DonationDetailScreen> createState() =>
      _DonationDetailScreenState();
}

class _DonationDetailScreenState extends ConsumerState<DonationDetailScreen> {
  late PageController _pageController;
  int _activeImageIndex = 0;
  bool _expandedDescription = false;

  StreamSubscription<DocumentSnapshot>? _subscription;
  Map<String, dynamic>? _liveDonation;
  Map<String, dynamic>? _donorProfile;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _listenToLiveDonation();
    _fetchDonorProfile();
  }

  Future<void> _fetchDonorProfile() async {
    final donorId = widget.donation['donorId']?.toString() ?? widget.donation['userId']?.toString();
    if (donorId != null && donorId.isNotEmpty) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(donorId).get();
        if (doc.exists && mounted) {
          setState(() {
            _donorProfile = doc.data();
          });
        }
      } catch (e) {
        debugPrint('Error fetching donor profile: $e');
      }
    }
  }

  void _listenToLiveDonation() {
    final docId =
        widget.donation['id']?.toString() ??
        widget.donation['donationId']?.toString();
    if (docId != null && docId.isNotEmpty) {
      _subscription = FirebaseFirestore.instance
          .collection('donations')
          .doc(docId)
          .snapshots()
          .listen(
            (snapshot) {
              if (snapshot.exists && mounted) {
                setState(() {
                  // snapshot.data() never includes the document id itself,
                  // so stamp it back on — otherwise every read of `d['id']`
                  // (e.g. CompletePickupScreen) goes null once this live
                  // update lands.
                  _liveDonation = {...snapshot.data()!, 'id': docId};
                });
              }
            },
            onError: (err) {
              debugPrint("Error listening to donation: $err");
            },
          );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _subscription?.cancel();
    super.dispose();
  }

  String? get _id =>
      widget.donation['id']?.toString() ??
      widget.donation['donationId']?.toString();
  Map<String, dynamic> get d => _liveDonation ?? widget.donation;

  List<String> _imagesFrom(Map<String, dynamic> d) {
    final imgs = d['images'];
    List<String> list = [];
    if (imgs is List) {
      list = imgs
          .map((e) => e.toString())
          .where((e) => !e.toLowerCase().endsWith('.pdf'))
          .toList();
    } else if (imgs is String && imgs.isNotEmpty) {
      list = [imgs];
    }

    if (list.isEmpty) {
      final otherKeys = [
        'imageUrl',
        'image_url',
        'image',
        'coverImageUrl',
        'cover_image_url',
      ];
      for (final key in otherKeys) {
        final val = d[key];
        if (val is String &&
            val.isNotEmpty &&
            !val.toLowerCase().endsWith('.pdf')) {
          list.add(val);
          break;
        } else if (val is List && val.isNotEmpty) {
          list.addAll(
            val
                .map((e) => e.toString())
                .where((e) => !e.toLowerCase().endsWith('.pdf')),
          );
          break;
        }
      }
    }
    return list;
  }

  void _showImageGallery(
    BuildContext context,
    List<String> images,
    int initialIndex,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ImageGalleryScreen(images: images, initialIndex: initialIndex),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = this.d;
    final images = _imagesFrom(d);

    final currentUserId = ref.watch(userIdProvider);
    final donorId = d['donorId'] ?? d['userId'];
    final isPostedByMe = currentUserId != null && currentUserId == donorId;

    // Use current user's name if it's their donation
    final String donorName = isPostedByMe
        ? (ref.watch(userNameProvider) ?? "You")
        : (d['donorName'] ??
              d['donor_name'] ??
              d['userName'] ??
              d['username'] ??
              d['name'] ??
              'Anonymous Donor');

    final String donorImage = isPostedByMe
        ? (ref.watch(userProfilePictureProvider) ?? "")
        : (d['donorImage'] ?? d['userImage'] ?? d['profilePicture'] ?? "");

    return Scaffold(
      backgroundColor: const Color(0xFFEEF2EF),
      body: CustomScrollView(
        slivers: [
          _buildAppBar(context, images),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  color: Colors.white,
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _donorCard(
                        donorName: donorName,
                        donorKarma: _donorProfile?['karma_points'] ?? d['donorKarma'] ?? 0,
                        donorImage: donorImage,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        d['title'] ?? 'No Title',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF111827),
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (d['status']?.toString().toLowerCase() == 'reserved' ||
                          d['status']?.toString().toLowerCase() ==
                              'pending_pickup' ||
                          d['status']?.toString().toLowerCase() ==
                              'payment_authorized') ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.orange.shade300),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_outline,
                                size: 16,
                                color: Colors.orange.shade800,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                "Reserved (Reservation Confirmed)",
                                style: TextStyle(
                                  color: Colors.orange.shade800,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                  _detailsGrid(
                    category: d['category'] ?? 'Other',
                    condition: d['condition'] ?? 'Used',
                    quantity: d['quantity'] ?? 1,
                  ),
                  const SizedBox(height: 24),
                  _descriptionBlock(d['description'] ?? ''),
                  // ── Food safety disclaimer ────────────────────
                  if (d['category'] == 'food') ...[
                    const SizedBox(height: 16),
                    _buildFoodSafetyBanner(
                      context,
                      d,
                      isPostedByMe,
                      currentUserId,
                    ),
                  ],
                  if (d['category'] == 'blood' &&
                      d['proof_document'] != null) ...[
                    const SizedBox(height: 24),
                    const Text(
                      'Verification Documents',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildVerificationSection(d['proof_document']),
                  ],
                  const SizedBox(height: 12),
                  _hiddenLocationCard(),
                  const SizedBox(height: 100),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _bottomBar(context, d, isPostedByMe, currentUserId),
    );
  }

  Widget _buildAppBar(BuildContext context, List<String> images) {
    return SliverAppBar(
      expandedHeight: 340,
      pinned: true,
      backgroundColor: Colors.white,
      elevation: 0,
      leading: Padding(
        padding: const EdgeInsets.all(8.0),
        child: InkWell(
          onTap: () => Navigator.pop(context),
          child: const CircleAvatar(
            backgroundColor: Colors.white,
            child: Icon(Icons.arrow_back, color: Colors.black),
          ),
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: InkWell(
            onTap: () {
              final title = d['title'] ?? d['itemTitle'] ?? d['donationTitle'] ?? 'Donation Item';
              final desc = d['description'] ?? '';
              
              String textToShare = '🎁 Look what\'s available for free on GiveLocally!\n\n'
                  '✨ Item: $title\n';
              if (desc.isNotEmpty) {
                textToShare += '📝 Details: $desc\n';
              }
              textToShare += '\nClaim it quickly before someone else does! Open the GiveLocally app to get it now. 💚';
              
              Share.share(textToShare);
            },
            child: const CircleAvatar(
              backgroundColor: Colors.white,
              child: Icon(Icons.share_outlined, color: Colors.black, size: 20),
            ),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              onPageChanged: (i) => setState(() => _activeImageIndex = i),
              itemCount: images.isEmpty ? 1 : images.length,
              itemBuilder: (context, i) {
                if (images.isEmpty) {
                  return _buildEmptyState();
                }

                final imageUrl = images[i];
                final bool hasRealImage =
                    imageUrl.isNotEmpty &&
                    imageUrl.startsWith('http') &&
                    !imageUrl.contains('example.com');

                if (!hasRealImage) {
                  return _buildEmptyState();
                }

                return GestureDetector(
                  onTap: () => _showImageGallery(context, images, i),
                  child: Hero(
                    tag: 'image_$i',
                    child: CachedNetworkImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Container(
                        color: Colors.grey.shade100,
                        child: const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                      errorWidget: (context, url, error) => _buildEmptyState(),
                    ),
                  ),
                );
              },
            ),
            Positioned(
              left: 16,
              bottom: 96,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B8A44),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  "FREE",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 10,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            Positioned(left: 16, bottom: 16, child: _thumbnailRow(images)),
            if (images.length > 1)
              Positioned(
                right: 16,
                bottom: 24,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(images.length, (index) {
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: _activeImageIndex == index ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: _activeImageIndex == index
                            ? Colors.white
                            : Colors.white.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _thumbnailRow(List<String> images) {
    final realImages = images
        .where(
          (url) =>
              url.isNotEmpty &&
              url.startsWith('http') &&
              !url.contains('example.com'),
        )
        .toList();

    if (realImages.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(realImages.length.clamp(0, 4), (i) {
        final active = i == _activeImageIndex;
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: InkWell(
            onTap: () {
              if (_activeImageIndex != i) {
                _pageController.animateToPage(
                  i,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                );
              }
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: active ? const Color(0xFF22C55E) : Colors.white.withOpacity(0.7),
                  width: active ? 3 : 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: CachedNetworkImage(
                  imageUrl: realImages[i],
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                    color: Colors.grey.shade100,
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 1),
                    ),
                  ),
                  errorWidget: (context, url, error) => Container(
                    color: Colors.grey.shade200,
                    child: Icon(
                      d['category'] == 'blood' ? Icons.bloodtype : Icons.image,
                      color: d['category'] == 'blood'
                          ? Colors.red.shade300
                          : Colors.grey,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Food safety disclaimer + report spoiled food
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildFoodSafetyBanner(
    BuildContext context,
    Map<String, dynamic> d,
    bool isPostedByMe,
    String? currentUserId,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Safety disclaimer card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8E1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFFCA28), width: 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFFF57F17),
                size: 20,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Food Safety Reminder: Please inspect the food before consuming. '
                  'Check the listing date and ask the donor about preparation details. '
                  'If something looks or smells off, do not consume it.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF5D4037),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        // Report spoiled food — only show to non-donor users
        if (!isPostedByMe && currentUserId != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () =>
                  _showReportSpoiledDialog(context, d, currentUserId),
              icon: const Icon(
                Icons.flag_outlined,
                size: 16,
                color: Colors.red,
              ),
              label: const Text(
                'Report spoiled food',
                style: TextStyle(color: Colors.red, fontSize: 12),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _showReportSpoiledDialog(
    BuildContext context,
    Map<String, dynamic> d,
    String reporterId,
  ) {
    String? selectedReason;
    final donationId = d['id'] ?? d['donationId'] ?? '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.report_problem_outlined, color: Colors.red),
              SizedBox(width: 8),
              Text('Report Spoiled Food'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Why are you reporting this food?',
                style: TextStyle(fontSize: 13, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              for (final reason in [
                'Food looks spoiled or mouldy',
                'Bad smell reported',
                'Past safe consumption date',
                'Incorrect listing details',
                'Other',
              ])
                RadioListTile<String>(
                  dense: true,
                  value: reason,
                  groupValue: selectedReason,
                  onChanged: (v) => setDialogState(() => selectedReason = v),
                  title: Text(reason, style: const TextStyle(fontSize: 13)),
                  contentPadding: EdgeInsets.zero,
                  activeColor: Colors.red,
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: selectedReason == null
                  ? null
                  : () async {
                      Navigator.of(ctx).pop();
                      try {
                        await FirebaseFirestore.instance
                            .collection('food_reports')
                            .add({
                              'donationId': donationId,
                              'reporterId': reporterId,
                              'reason': selectedReason,
                              'donorId': d['donorId'] ?? d['userId'] ?? '',
                              'itemTitle': d['title'] ?? '',
                              'status': 'pending',
                              'createdAt': FieldValue.serverTimestamp(),
                            });
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Report submitted. Thank you for keeping the community safe.',
                              ),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Failed to submit report: $e'),
                            ),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final category = (d['category'] ?? '').toString().toLowerCase();
    final isBlood = category == 'blood';
    final isFood = category == 'food';
    final isAppliances = category == 'appliances';
    final isStationery = category == 'stationery';
    final isRequest = d['isRequest'] == true;

    List<Color> gradientColors;
    IconData icon;
    String label;

    if (isBlood) {
      gradientColors = [Colors.red.shade400, Colors.red.shade700];
      icon = Icons.bloodtype;
      label = "BLOOD DONATION REQUEST";
    } else if (isFood) {
      gradientColors = [const Color(0xFF81C784), const Color(0xFF4CAF50)];
      icon = Icons.restaurant;
      label = "FOOD DONATION";
    } else if (isAppliances) {
      gradientColors = [const Color(0xFF64B5F6), const Color(0xFF1E88E5)];
      icon = Icons.kitchen;
      label = "APPLIANCE DONATION";
    } else if (isStationery) {
      gradientColors = [const Color(0xFFFFB74D), const Color(0xFFF57C00)];
      icon = Icons.book;
      label = "STATIONERY DONATION";
    } else if (isRequest) {
      gradientColors = [Colors.green.shade400, Colors.green.shade700];
      icon = Icons.campaign;
      label = "ITEM REQUEST";
    } else {
      gradientColors = [Colors.grey.shade300, Colors.grey.shade400];
      icon = Icons.image;
      label = "DONATION ITEM";
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 80, color: Colors.white.withOpacity(0.9)),
            const SizedBox(height: 12),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _donorCard({
    required String donorName,
    required dynamic donorKarma,
    String? donorImage,
  }) {
    final bool isYou =
        ref.watch(userIdProvider) == (d['donorId'] ?? d['userId']);
    final double rating =
        (d['userRating'] ?? d['donorRating'] ?? d['averageRating'] ?? 0.0)
            .toDouble();
    final int reviews = d['reviewsCount'] ?? 0;

    return Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: const Color(0xFF1B4332),
              backgroundImage: donorImage != null && donorImage.isNotEmpty
                  ? NetworkImage(donorImage)
                  : null,
              child: donorImage == null || donorImage.isEmpty
                  ? const Icon(Icons.person, color: Colors.white, size: 28)
                  : null,
            ),
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.verified,
                  color: Color(0xFF22C55E),
                  size: 16,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    donorName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: Color(0xFF111827),
                    ),
                  ),
                  if (isYou) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        "YOU",
                        style: TextStyle(
                          color: Color(0xFF2E7D32),
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Row(
                    children: List.generate(5, (index) {
                      return Icon(
                        index < rating.floor() ? Icons.star : Icons.star_border,
                        color: const Color(0xFFF59E0B),
                        size: 14,
                      );
                    }),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${rating.toStringAsFixed(1)} ($reviews reviews)',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF6B7280),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.auto_awesome,
                    color: Color(0xFFF59E0B),
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    donorKarma.toString(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: Color(0xFF111827),
                    ),
                  ),
                ],
              ),
              const Text(
                'KARMA',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF9CA3AF),
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detailsGrid({
    required String category,
    required String condition,
    required dynamic quantity,
  }) {
    Widget tile({
      required String label,
      required String value,
      required IconData icon,
      required Color iconColor,
      required Color bgColor,
    }) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                color: Color(0xFF9CA3AF),
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 15,
                color: Color(0xFF111827),
              ),
            ),
          ],
        ),
      );
    }

    final qty = quantity is num ? quantity.toString() : quantity.toString();
    final timeStr = d['preferred_pickup_time'] ?? d['time'] ?? 'Flexible';

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.4,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        tile(
          label: 'CATEGORY',
          value: _pretty(category),
          icon: Icons.bolt,
          iconColor: const Color(0xFF2E7D32),
          bgColor: const Color(0xFFE8F5E9),
        ),
        tile(
          label: category == 'blood' ? 'BLOOD TYPE' : 'CONDITION',
          value: category == 'blood'
              ? (d['blood_type'] ?? d['blood_group'] ?? 'N/A')
              : _pretty(condition),
          icon: Icons.check_circle_outline,
          iconColor: const Color(0xFF2563EB),
          bgColor: const Color(0xFFEFF6FF),
        ),
        tile(
          label: category == 'blood' ? 'UNITS NEEDED' : 'QUANTITY',
          value: category == 'blood'
              ? '${d['units_needed'] ?? 1} Unit'
              : '$qty Unit',
          icon: Icons.inventory_2_outlined,
          iconColor: const Color(0xFF9333EA),
          bgColor: const Color(0xFFF3E8FF),
        ),
        tile(
          label: category == 'blood' ? 'HOSPITAL' : 'PICKUP TIME',
          value: category == 'blood'
              ? (d['hospital_name'] ?? 'Local Hospital')
              : timeStr,
          icon: Icons.access_time,
          iconColor: const Color(0xFFD97706),
          bgColor: const Color(0xFFFEF3C7),
        ),
      ],
    );
  }

  Widget _buildVerificationSection(String url) {
    final isPdf = url.toLowerCase().endsWith('.pdf');
    return InkWell(
      onTap: () async {
        final uri = Uri.parse(url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.black.withOpacity(0.06)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isPdf ? Colors.red.shade50 : Colors.blue.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isPdf ? Icons.picture_as_pdf : Icons.image,
                color: isPdf ? Colors.red.shade600 : Colors.blue.shade600,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isPdf ? 'Medical Requisition.pdf' : 'Medical Requisition',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF111827),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isPdf ? 'Open in browser' : 'Tap to view proof',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.open_in_new, size: 18, color: Colors.grey.shade400),
          ],
        ),
      ),
    );
  }

  String _pretty(String v) {
    if (v.isEmpty) return v;
    final s = v.replaceAll('_', ' ').trim();
    return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  }

  Widget _descriptionBlock(String description) {
    if (description.trim().isEmpty) {
      return const Text(
        'No description provided.',
        style: TextStyle(color: Color(0xFF6B7280), height: 1.5),
      );
    }

    final text = description.trim();
    final maxLines = _expandedDescription ? 20 : 4;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: Color(0xFF2E7D32),
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'DESCRIPTION',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  letterSpacing: 0.5,
                  color: Color(0xFF111827),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, constraints) {
            final span = TextSpan(
              text: text,
              style: const TextStyle(
                color: Color(0xFF374151),
                height: 1.5,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            );
            final tp = TextPainter(
              text: span,
              maxLines: 2,
              textDirection: TextDirection.ltr,
            );
            tp.layout(maxWidth: constraints.maxWidth);

            final isOverflowing = tp.didExceedMaxLines;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  maxLines: _expandedDescription ? null : 2,
                  overflow: _expandedDescription ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF374151),
                    height: 1.5,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (isOverflowing) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => setState(() => _expandedDescription = !_expandedDescription),
                    child: Text(
                      _expandedDescription ? 'Read less' : 'Read more',
                      style: const TextStyle(
                        color: Color(0xFF2E7D32),
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _hiddenLocationCard() {
    final isBlood = d['category']?.toString().toLowerCase() == 'blood';
    final city = d['location'] is Map && d['location']['city'] != null 
        ? d['location']['city'] 
        : (d['city'] ?? d['address']?.toString().split(',').first ?? 'Unknown');

    return Column(
      children: [
        // Card 1: Location Hidden + Approximate Location
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.location_on_outlined,
                        color: Color(0xFF2E7D32),
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'LOCATION',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF111827),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF869A8E), Color(0xFF718778)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.3),
                            ),
                          ),
                          child: Icon(
                            isBlood
                                ? Icons.chat_bubble_outline
                                : Icons.lock_outline,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isBlood ? 'Coordinate via Chat' : 'Location Hidden',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isBlood
                              ? 'Connect to share exact location'
                              : 'Exact address revealed after claiming the item',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: Colors.grey.shade100),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.green.shade100.withOpacity(0.5)),
                      ),
                      child: const Icon(
                        Icons.near_me_outlined,
                        color: Color(0xFF2E7D32),
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'APPROXIMATE LOCATION',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF9CA3AF),
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$city (approximate)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              color: Color(0xFF111827),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        
        // Card 2: Platform Fee
        if (!isBlood)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFD1FAE5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B4332),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.currency_rupee,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Platform Fee',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                                color: Color(0xFF111827),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B4332),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Text(
                              '₹9',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'A small fee to support GiveLocally and ensure genuine requests only.',
                        style: TextStyle(
                          color: Color(0xFF166534),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Color(0xFFD1FAE5), height: 1),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: Color(0xFF166534),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Exact address unlocked immediately after payment',
                          style: TextStyle(
                            color: const Color(0xFF166534).withOpacity(0.8),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        
        if (!isBlood) const SizedBox(height: 16),

        // Card 3: Privacy
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFEF3C7)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.shield_outlined,
                color: Color(0xFFD97706),
                size: 18,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Your privacy is protected. Only an approximate zone is visible until both parties confirm.',
                  style: TextStyle(
                    color: Color(0xFF92400E),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bottomBar(
    BuildContext context,
    Map<String, dynamic> d,
    bool isPostedByMe,
    String? currentUserId,
  ) {
    final images = _imagesFrom(d);
    final isRequest = d['isRequest'] == true;
    final String? claimedBy =
        d['claimed_by'] ?? d['receiverId'] ?? d['claimedBy'];
    final bool isReservedByMe =
        currentUserId != null && claimedBy == currentUserId;
    final String? statusRaw = d['status']?.toString().toLowerCase();
    final bool isReserved =
        statusRaw == 'reserved' ||
        statusRaw == 'pending_pickup' ||
        statusRaw == 'payment_authorized';

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 12,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Row(
          children: [
            if (isRequest) ...[
              if (!isPostedByMe)
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF22C55E),
                        foregroundColor: Colors.black,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      onPressed: () {
                        final id = _id;
                        if (id != null) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ChatScreen(
                                donationId: id,
                                itemName: (d['title'] ?? 'Item').toString(),
                                itemImage: images.isNotEmpty
                                    ? images.first
                                    : null,
                                requesterId: currentUserId,
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text(
                        'Offer Item (Chat)',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Container(
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: const Text(
                      'This is your item request',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                ),
            ] else ...[
              if (isPostedByMe)
                Expanded(
                  child: isReserved
                      ? SizedBox(
                          height: 56,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1E4B33),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      CompletePickupScreen(donation: d),
                                ),
                              );
                            },
                            child: const Text(
                              'Verify Pickup Code',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        )
                      : Container(
                          height: 56,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: const Text(
                            'This is your donation',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                )
              else ...[
                if (d['category']?.toString().toLowerCase() == 'blood')
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF22C55E),
                          foregroundColor: Colors.black,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        onPressed: () {
                          final id = _id;
                          if (id != null) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ChatScreen(
                                  donationId: id,
                                  itemName: (d['title'] ?? 'Item').toString(),
                                  itemImage: images.isNotEmpty
                                      ? images.first
                                      : null,
                                  requesterId: currentUserId,
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: const Text(
                          'Chat to Coordinate',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  )
                else ...[
                  Container(
                    width: 64,
                    height: 56,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFD1FAE5)),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          final id = _id;
                          if (id != null) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ChatScreen(
                                  donationId: id,
                                  itemName: (d['title'] ?? 'Item').toString(),
                                  itemImage: images.isNotEmpty
                                      ? images.first
                                      : null,
                                  requesterId: currentUserId,
                                ),
                              ),
                            );
                          }
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.chat_bubble_outline,
                              color: Color(0xFF166534),
                              size: 20,
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Chat',
                              style: TextStyle(
                                color: Color(0xFF166534),
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: isReserved
                        ? (isReservedByMe
                              ? SizedBox(
                                  height: 56,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF22C55E),
                                      foregroundColor: Colors.black,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(28),
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              PickupCodeScreen(initialData: d),
                                        ),
                                      );
                                    },
                                    child: const Text(
                                      'View Pickup Code',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                )
                              : Container(
                                  height: 56,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(28),
                                    border: Border.all(
                                      color: Colors.grey.shade300,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: const [
                                      Icon(
                                        Icons.lock_outline,
                                        color: Colors.grey,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Reserved Item',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.grey,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ],
                                  ),
                                ))
                        : Container(
                            height: 56,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF337651), Color(0xFF1D4A32)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onPressed: () {
                                context.push(
                                  AppRouter.reserveItem,
                                  extra: {
                                    ...d,
                                    'id':
                                        _id ?? d['id'] ?? d['donationId'] ?? '',
                                  },
                                );
                              },
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    d['category'] == 'blood'
                                        ? 'Opt In to Donate →'
                                        : 'Claim Item →',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 18,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    d['category'] == 'blood'
                                        ? '₹ 9 PROMISE FEE'
                                        : '₹ 9 PLATFORM FEE',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.8),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class ImageGalleryScreen extends StatefulWidget {
  final List<String> images;
  final int initialIndex;

  const ImageGalleryScreen({
    super.key,
    required this.images,
    required this.initialIndex,
  });

  @override
  State<ImageGalleryScreen> createState() => _ImageGalleryScreenState();
}

class _ImageGalleryScreenState extends State<ImageGalleryScreen> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PhotoViewGallery.builder(
            scrollPhysics: const BouncingScrollPhysics(),
            builder: (BuildContext context, int index) {
              return PhotoViewGalleryPageOptions(
                imageProvider: NetworkImage(widget.images[index]),
                initialScale: PhotoViewComputedScale.contained,
                minScale: PhotoViewComputedScale.contained * 0.5,
                maxScale: PhotoViewComputedScale.covered * 4,
                heroAttributes: PhotoViewHeroAttributes(tag: 'image_$index'),
              );
            },
            itemCount: widget.images.length,
            loadingBuilder: (context, event) => const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
            pageController: _pageController,
            onPageChanged: (index) {
              setState(() {
                _currentIndex = index;
              });
            },
            backgroundDecoration: const BoxDecoration(color: Colors.black),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 16,
            left: 16,
            child: CircleAvatar(
              backgroundColor: Colors.black.withOpacity(0.5),
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
          if (widget.images.length > 1)
            Positioned(
              bottom: 40,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_currentIndex + 1} / ${widget.images.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
