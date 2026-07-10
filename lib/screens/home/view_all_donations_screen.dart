import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../providers/auth_provider.dart';
import '../../providers/donations_provider.dart';
import '../../services/api_service.dart';
import '../../widgets/ListView/urgent_blood_request_card.dart';
import '../../routes/app_router.dart';

class ViewAllDonationsScreen extends ConsumerStatefulWidget {
  final String title;
  final String category;
  final List<String>? categories;
  final double lat;
  final double lng;

  const ViewAllDonationsScreen({
    super.key,
    required this.title,
    required this.category,
    this.categories,
    required this.lat,
    required this.lng,
  });

  @override
  ConsumerState<ViewAllDonationsScreen> createState() =>
      _ViewAllDonationsScreenState();
}

class _ViewAllDonationsScreenState
    extends ConsumerState<ViewAllDonationsScreen> {
  late Future<List<dynamic>> _fetchFuture;
  final ApiService _apiService = ApiService();
  double? _currentRadius; // Default to null to see everything initially
  final ScrollController _scrollController = ScrollController();
  int _donationsLimit = 50;
  static const int _pageSize = 50;

  @override
  void initState() {
    super.initState();
    _initFetch();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final threshold = _scrollController.position.maxScrollExtent - 300;
    if (_scrollController.position.pixels >= threshold) {
      if (widget.category != "requests") {
        final streamAsync = ref.read(viewAllDonationsStreamProvider((
          lat: widget.lat,
          lng: widget.lng,
          category: widget.category.trim(),
          categories: widget.categories,
          limit: _donationsLimit,
        )));

        if (!streamAsync.isLoading && streamAsync.valueOrNull != null) {
          if (streamAsync.valueOrNull!.length >= _donationsLimit) {
            setState(() => _donationsLimit += _pageSize);
          }
        }
      }
    }
  }

  void _initFetch() {
    final String? categoryOrNull = widget.category.trim().isEmpty
        ? null
        : widget.category.trim();

    if (widget.category == "requests") {
      _fetchFuture = _apiService.getItemRequests(
        latitude: widget.lat,
        longitude: widget.lng,
      ).then((res) => (res['requests'] as List<dynamic>? ?? []));
    } else {
      _fetchFuture = widget.categories != null
          ? _apiService.fetchMultipleCategories(
              lat: widget.lat,
              lng: widget.lng,
              categories: widget.categories!,
              radiusKm: _currentRadius ?? 10000.0,
              limit: 50,
            )
          : _apiService.fetchNearbyDonations(
              lat: widget.lat,
              lng: widget.lng,
              category: categoryOrNull,
              radiusKm: _currentRadius ?? 10000.0,
              limit: 50,
              forceRefresh: true, // always bypass cache so newest items show first
            );
    }
  }

  List<dynamic> _applySorting(List<dynamic> items) {
    List<dynamic> sortedItems = List.from(items);
    // STICKY SORT: Always sort by latest first
    sortedItems.sort((a, b) {
      final dateA = _extractDateTime(a);
      final dateB = _extractDateTime(b);
      return dateB.compareTo(dateA); // Newest first
    });
    return sortedItems;
  }

  DateTime _extractDateTime(dynamic item) {
    // Only use actual creation timestamps — never expiry/pickup dates
    // (those are future dates and would sort old items ahead of new ones)
    final dateData =
        item['createdAt'] ??
        item['created_at'] ??
        item['timestamp'];

    if (dateData == null) return DateTime(2000); // unknown → sort to bottom

    if (dateData is Map) {
      final seconds = dateData['_seconds'] ?? dateData['seconds'] ?? 0;
      return DateTime.fromMillisecondsSinceEpoch((seconds as int) * 1000);
    }
    if (dateData is int) {
      if (dateData < 10000000000)
        return DateTime.fromMillisecondsSinceEpoch(dateData * 1000);
      return DateTime.fromMillisecondsSinceEpoch(dateData);
    }
    if (dateData is String)
      return DateTime.tryParse(dateData) ?? DateTime(2000);

    return DateTime(2000);
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(userIdProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.title,
          style: const TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: widget.category == "requests"
                ? _buildRequestsList(currentUserId)
                : _buildDonationsStream(currentUserId),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 2,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.tune, size: 20, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          const Text(
            "Distance:",
            style: TextStyle(
              fontSize: 15,
              color: Colors.grey,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _distancePill("All", null),
                  _distancePill("< 1km", 1.0),
                  _distancePill("< 5km", 5.0),
                  _distancePill("< 10km", 10.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _distancePill(String label, double? value) {
    bool isSelected = _currentRadius == value;
    return GestureDetector(
      onTap: () {
        setState(() {
          _currentRadius = value;
          _initFetch();
        });
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2E7D32) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF2E7D32) : Colors.grey.shade300,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : const Color(0xFF2E7D32),
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildVerticalListCard(
    BuildContext context,
    dynamic item,
    bool isPostedByMe,
  ) {
    final isRequest = widget.category == "requests" || item['isRequest'] == true;
    final images = item['images'];
    String imageUrl = '';
    if (images is List) {
      for (final e in images) {
        final s = e?.toString() ?? '';
        if (s.startsWith('http')) { imageUrl = s; break; }
      }
    }

    final String? statusRaw = item['status']?.toString().toLowerCase();
    final bool isReserved = statusRaw == 'reserved' ||
        statusRaw == 'pending_pickup' ||
        statusRaw == 'payment_authorized';

    final String donorName =
        item['donor_name'] ??
        item['donorName'] ??
        item['userName'] ??
        item['username'] ??
        item['name'] ??
        "Donor";
    final String userRating =
        (item['userRating'] ??
                item['donorRating'] ??
                item['averageRating'] ??
                "4.5")
            .toString();

    // Format distance nicely
    String distanceStr = "Nearby";
    final distVal = item['distance_km'] ?? item['distance'];
    if (distVal != null && distVal is num) {
      final d = distVal.toDouble();
      distanceStr = d < 1
          ? "${(d * 1000).toInt()}m away"
          : "${d.toStringAsFixed(1)}km away";
    }

    // Format time ago nicely
    final createdAt = item['createdAt'] ?? item['timestamp'] ?? item['created_at'];
    String timeAgoStr = "Just now";
    if (createdAt != null) {
      DateTime? dt;
      if (createdAt is Timestamp) {
        dt = createdAt.toDate();
      } else if (createdAt is String) {
        dt = DateTime.tryParse(createdAt);
      } else if (createdAt is int) {
        dt = DateTime.fromMillisecondsSinceEpoch(createdAt);
      }
      
      if (dt != null) {
        final diff = DateTime.now().difference(dt);
        if (diff.inDays > 0) {
          timeAgoStr = "${diff.inDays}d ago";
        } else if (diff.inHours > 0) {
          timeAgoStr = "${diff.inHours}h ago";
        } else if (diff.inMinutes > 0) {
          timeAgoStr = "${diff.inMinutes}m ago";
        }
      }
    }

    final String title = item['title'] ?? item['item_name'] ?? "Item";
    final String description = item['description'] ?? "No description provided.";

    return InkWell(
      onTap: () {
        if (isRequest) {
          final requestItem = Map<String, dynamic>.from(item);
          requestItem['title'] = item['item_name'] ?? item['title'] ?? "Request";
          requestItem['description'] = item['reason'] ?? item['description'] ?? "";
          requestItem['condition'] = item['desired_condition'] ?? item['condition'] ?? "Requested";
          requestItem['quantity'] = item['quantity'] ?? 1;
          requestItem['id'] = item['id'] ?? item['requestId'];
          requestItem['isRequest'] = true;
          context.goToDonationDetail(requestItem);
        } else {
          context.goToDonationDetail(item as Map<String, dynamic>);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // IMAGE SECTION
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  child: isRequest
                      ? Container(
                          height: 220,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.green.shade400, Colors.green.shade700],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: const Center(
                            child: Icon(Icons.campaign, color: Colors.white, size: 60),
                          ),
                        )
                      : imageUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: imageUrl,
                              height: 220,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              memCacheWidth: 600,
                              errorWidget: (c, e, s) => _imagePlaceholder(item['category']),
                            )
                          : _imagePlaceholder(item['category']),
                ),
                // Overlay Gradient
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withOpacity(0.3),
                          Colors.transparent,
                          Colors.transparent,
                          Colors.black.withOpacity(0.6),
                        ],
                      ),
                    ),
                  ),
                ),
                // Top Left Badge
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isReserved ? Colors.red.shade600 : const Color(0xFF2E7D32),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isReserved) ...[
                          const Icon(Icons.lock_outline, color: Colors.white, size: 14),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          isReserved ? "Reserved" : "FREE",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Top Right My Post Badge OR Heart
                Positioned(
                  top: 12,
                  right: 12,
                  child: isPostedByMe
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle_outline, color: Colors.greenAccent, size: 14),
                              const SizedBox(width: 4),
                              const Text(
                                "My Post",
                                style: TextStyle(
                                  color: Colors.greenAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.favorite_border, color: Colors.grey, size: 18),
                        ),
                ),
                // Bottom Left Distance
                Positioned(
                  bottom: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.near_me, color: Colors.white, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          distanceStr,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
                // Bottom Right Time
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.access_time, color: Colors.white, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          timeAgoStr,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            // DETAILS SECTION
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1C1E),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.grey,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 1,
                    color: Colors.grey.shade100,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: const Color(0xFF2E7D32),
                        child: const Icon(Icons.person, size: 18, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isPostedByMe ? "You" : donorName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Color(0xFF1A1C1E),
                              ),
                            ),
                            if (!isPostedByMe)
                              Row(
                                children: [
                                  Row(
                                    children: List.generate(4, (index) => const Icon(Icons.star, color: Colors.amber, size: 12))
                                      ..add(const Icon(Icons.star_border, color: Colors.amber, size: 12)),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    userRating,
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            if (isPostedByMe)
                              Row(
                                children: [
                                  Row(
                                    children: List.generate(4, (index) => const Icon(Icons.star, color: Colors.amber, size: 12))
                                      ..add(const Icon(Icons.star_half, color: Colors.amber, size: 12)),
                                  ),
                                  const SizedBox(width: 4),
                                  const Text(
                                    "4.5",
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      if (isPostedByMe)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F8E9),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFA5D6A7), width: 1),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.edit, color: Color(0xFF2E7D32), size: 14),
                              SizedBox(width: 4),
                              Text(
                                "Edit Post",
                                style: TextStyle(
                                  color: Color(0xFF2E7D32),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (isReserved)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.red.shade200, width: 1),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_outline, color: Colors.red.shade600, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                "Reserved",
                                style: TextStyle(
                                  color: Colors.red.shade600,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2E7D32),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            "Request",
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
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
    );
  }



  Widget _buildRequestCard(BuildContext context, dynamic item) {
    final String requesterId = item['userId'] ??
        item['user_id'] ??
        item['donorId'] ??
        item['donor_id'] ??
        item['requesterId'] ??
        item['requester_id'] ??
        item['creatorId'] ??
        item['creator_id'] ??
        '';
    final title = item['item_name'] ?? item['title'] ?? "Requested Item";
    final category = item['category'] ?? "Other";
    final condition = item['desired_condition'] ?? item['condition'] ?? "Any";
    final quantity = item['quantity'] ?? 1;
    final reason = item['reason'] ?? item['description'] ?? "No reason provided.";

    debugPrint('GIVELOCALLY_DEBUG: Item keys (view all): ${item.keys}');
    debugPrint('GIVELOCALLY_DEBUG: Resolved requesterId (view all) = $requesterId');

    return FutureBuilder<DocumentSnapshot?>(
      future: requesterId.isEmpty
          ? Future<DocumentSnapshot?>.value(null)
          : FirebaseFirestore.instance.collection('users').doc(requesterId).get(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('GIVELOCALLY_DEBUG: Firestore query error (view all): ${snapshot.error}');
        }

        String displayName = "Requester";
        String? profilePic;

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
          profilePic = data?['profilePicture'];
        } else {
          final name = item['name'] ??
              item['userName'] ??
              item['user_name'] ??
              item['username'] ??
              item['displayName'] ??
              item['display_name'] ??
              item['requesterName'] ??
              item['requester_name'] ??
              item['donorName'] ??
              item['donor_name'];
          if (name != null && name.toString().trim().isNotEmpty) {
            displayName = name.toString();
          } else {
            final rawDonorName = item['donor_name'] ?? item['donorName'];
            if (rawDonorName != null &&
                rawDonorName.toString().trim().isNotEmpty &&
                !rawDonorName.toString().toLowerCase().contains('donor')) {
              displayName = rawDonorName.toString();
            }
          }
        }

        final requesterImage = profilePic ?? item['userImage'] ?? item['donorImage'] ?? item['profilePicture'] ?? "";

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
            border: Border.all(color: Colors.grey.shade100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Requester Profile and Tag
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: const Color(0xFFE5E7EB),
                    backgroundImage: requesterImage.isNotEmpty
                        ? NetworkImage(requesterImage)
                        : null,
                    child: requesterImage.isEmpty
                        ? const Icon(Icons.person, color: Color(0xFF6B7280), size: 20)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: Color(0xFF111827),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade100),
                    ),
                    child: const Text(
                      "REQUEST",
                      style: TextStyle(
                        color: Color(0xFF1D4ED8),
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Title
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 8),

              // Details Row: Category, Condition, Quantity
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildRequestBadge(Icons.category_outlined, "Category: ${category[0].toUpperCase()}${category.substring(1)}"),
                  _buildRequestBadge(Icons.star_outline, "Condition: ${condition[0].toUpperCase()}${condition.substring(1)}"),
                  _buildRequestBadge(Icons.inventory_2_outlined, "Qty: $quantity"),
                ],
              ),
              const SizedBox(height: 12),

              // Reason Box
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF3F4F6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "REASON FOR REQUEST",
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF6B7280),
                        letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  reason,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF374151),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  },
);
}

  Widget _buildDonationsStream(String? currentUserId) {
    final streamAsync = ref.watch(viewAllDonationsStreamProvider((
      lat: widget.lat,
      lng: widget.lng,
      category: widget.category.trim(),
      categories: widget.categories,
      limit: _donationsLimit,
    )));

    final rawItems = streamAsync.valueOrNull ?? [];

    if (rawItems.isEmpty && streamAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (rawItems.isEmpty && streamAsync.hasError) {
      return Center(child: Text("Error: ${streamAsync.error}"));
    }

    final items = _applySorting(rawItems);
    final filtered = items.where((item) {
      if (item['category'] != 'blood') return true;
      final verificationStatus = item['verification_status'] ?? 'approved';
      final isPostedByMe = currentUserId != null &&
          (item['donorId'] == currentUserId || item['userId'] == currentUserId);
      return verificationStatus == 'approved' || isPostedByMe;
    }).where((item) {
      if (_currentRadius == null) return true;
      final distVal = item['distance_km'] ?? item['distance'];
      if (distVal == null) return true;
      return (distVal as num).toDouble() <= _currentRadius!;
    }).toList();

    if (filtered.isEmpty) {
      return ListView(children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.3),
        const Center(child: Text("No items found in this range.")),
        const Center(
          child: Text(
            "Try increasing the distance filter.",
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ),
      ]);
    }

    // If we've pulled back exactly as many docs as we asked for, there may
    // be more — show a small loading footer while the next page streams in.
    final mayHaveMore = rawItems.length >= _donationsLimit || streamAsync.isLoading;

        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.all(16),
          itemCount: filtered.length + 1 + (mayHaveMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    Text(
                      "Showing ${filtered.length} results",
                      style: const TextStyle(
                        color: Colors.grey,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        height: 1,
                        color: Colors.grey.shade300,
                      ),
                    ),
                  ],
                ),
              );
            }
            final itemIndex = index - 1;

            if (itemIndex >= filtered.length) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final item = filtered[itemIndex];
            final isPostedByMe = currentUserId != null &&
                (item['donorId'] == currentUserId || item['userId'] == currentUserId);
            if (item['category'] == 'blood') {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  onTap: () => context.goToDonationDetail(item as Map<String, dynamic>),
                  borderRadius: BorderRadius.circular(16),
                  child: UrgentBloodRequestCard(donation: item, isPostedByMe: isPostedByMe),
                ),
              );
            }
            return _buildVerticalListCard(context, item, isPostedByMe);
          },
        );
  }

  Widget _buildRequestsList(String? currentUserId) {
    return FutureBuilder<List<dynamic>>(
      future: _fetchFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text("Error: ${snapshot.error}"));
        }
        final items = snapshot.data ?? [];
        if (items.isEmpty) {
          return ListView(children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.3),
            const Center(child: Text("No requests found.")),
          ]);
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          itemBuilder: (context, index) => _buildRequestCard(context, items[index]),
        );
      },
    );
  }

  Widget _imagePlaceholder(dynamic category) {
    final cat = category?.toString() ?? '';
    IconData icon;
    Color color;
    switch (cat) {
      case 'food': icon = Icons.restaurant; color = Colors.orange; break;
      case 'blood': icon = Icons.bloodtype; color = Colors.red; break;
      case 'clothes': icon = Icons.checkroom; color = Colors.teal; break;
      case 'toys_games': icon = Icons.toys; color = Colors.pink; break;
      case 'stationery': icon = Icons.book; color = Colors.purple; break;
      default: icon = Icons.inventory_2; color = Colors.grey;
    }
    return Container(
      height: 200,
      width: double.infinity,
      color: color.withOpacity(0.08),
      child: Icon(icon, color: color.withOpacity(0.4), size: 60),
    );
  }

  Widget _buildRequestBadge(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF6B7280)),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF4B5563),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
