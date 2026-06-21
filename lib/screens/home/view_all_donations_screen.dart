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
      setState(() => _donationsLimit += _pageSize);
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
          Icon(Icons.tune, size: 18, color: Colors.green.shade700),
          const SizedBox(width: 8),
          const Text(
            "Distance Filter:",
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFF1A1C1E),
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 12),
          _distanceDropdown(),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _distanceDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<double?>(
          value: _currentRadius,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down, color: Colors.green.shade700),
          style: TextStyle(
            color: Colors.green.shade900,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
          items: [
            const DropdownMenuItem<double?>(
              value: null,
              child: Text("All"),
            ),
            ...[1.0, 3.0, 5.0, 10.0, 50.0].map((radius) {
              return DropdownMenuItem<double?>(
                value: radius,
                child: Text("${radius.toInt()} km"),
              );
            }),
          ],
          onChanged: (val) {
            setState(() {
              _currentRadius = val;
              _initFetch();
            });
          },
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
    final String userImage =
        item['userImage'] ?? item['donorImage'] ?? item['profilePicture'] ?? "";
    final String userRating =
        (item['userRating'] ??
                item['donorRating'] ??
                item['averageRating'] ??
                "4.5")
            .toString();

    // Format distance nicely
    String distanceStr = "Nearby";
    if (item['distance'] != null) {
      final d = item['distance'];
      distanceStr = d < 1
          ? "${(d * 1000).toInt()}m away"
          : "${d.toStringAsFixed(1)}km away";
    }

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
      child: Opacity(
        opacity: isReserved ? 0.75 : 1.0,
        child: Container(
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: isReserved ? const Color(0xFFF5F5F5) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: isReserved ? Border.all(color: Colors.grey.shade300) : null,
            boxShadow: [
              if (!isReserved)
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    child: isRequest
                        ? Container(
                            height: 200,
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
                                height: 200,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                memCacheWidth: 600,
                                errorWidget: (c, e, s) => _imagePlaceholder(item['category']),
                              )
                            : _imagePlaceholder(item['category']),
                  ),
                  if (isReserved)
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(16),
                        ),
                        child: Container(
                          color: Colors.black.withOpacity(0.35),
                          alignment: Alignment.center,
                          child: Transform.rotate(
                            angle: -0.35,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.6),
                                  width: 2,
                                ),
                              ),
                              child: const Text(
                                'RESERVED',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!isReserved)
                    Positioned(
                      top: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: Text(
                          isRequest ? "Request" : "Free",
                          style: TextStyle(
                            color: isRequest ? Colors.blue.shade700 : const Color(0xFF4CAF50),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                if (isPostedByMe)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade100,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        "My Post",
                        style: TextStyle(
                          color: Colors.blue.shade700,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          isRequest ? (item['item_name'] ?? item['title'] ?? "Request") : (item['title'] ?? "Item"),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF212121),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        distanceStr,
                        style: TextStyle(
                          color: Colors.green.shade700,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "${item['category'] ?? 'General'}",
                    style: const TextStyle(
                      color: Color(0xFF757575),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.grey.shade200,
                        backgroundImage: userImage.isNotEmpty
                            ? NetworkImage(userImage)
                            : null,
                        child: userImage.isEmpty
                            ? const Icon(
                                Icons.person,
                                size: 20,
                                color: Colors.grey,
                              )
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isPostedByMe ? "You" : donorName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Color(0xFF212121),
                              ),
                            ),
                            Row(
                              children: [
                                const Icon(
                                  Icons.star,
                                  color: Colors.amber,
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  userRating,
                                  style: const TextStyle(
                                    color: Color(0xFF757575),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!isPostedByMe)
                        ElevatedButton.icon(
                          onPressed: isReserved
                              ? null
                              : () => context.goToDonationDetail(
                                    item as Map<String, dynamic>,
                                  ),
                          icon: isReserved 
                              ? const Icon(Icons.lock_outline, size: 16) 
                              : const SizedBox.shrink(),
                          label: Text(
                            isReserved ? "Reserved" : "Request",
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isReserved 
                                ? Colors.grey.shade200 
                                : const Color(0xFFF1F8E9),
                            foregroundColor: isReserved 
                                ? Colors.grey.shade600 
                                : const Color(0xFF4CAF50),
                            elevation: 0,
                            padding: EdgeInsets.symmetric(
                              horizontal: isReserved ? 14 : 20,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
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
      ), // Close Opacity
    ); // Close InkWell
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

    return streamAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text("Error: $e")),
      data: (rawItems) {
        final items = _applySorting(rawItems);
        final filtered = items.where((item) {
          if (item['category'] != 'blood') return true;
          final verificationStatus = item['verification_status'] ?? 'approved';
          final isPostedByMe = currentUserId != null &&
              (item['donorId'] == currentUserId || item['userId'] == currentUserId);
          return verificationStatus == 'approved' || isPostedByMe;
        }).where((item) {
          if (_currentRadius == null) return true;
          final dist = item['distance'];
          return dist == null || (dist as double) <= _currentRadius!;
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
        final mayHaveMore = rawItems.length >= _donationsLimit;

        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.all(16),
          itemCount: filtered.length + (mayHaveMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index >= filtered.length) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final item = filtered[index];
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
