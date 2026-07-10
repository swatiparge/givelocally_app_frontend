import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../routes/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../providers/donations_provider.dart';
import '../../providers/preferences_provider.dart';
import '../../services/api_service.dart';
import '../../services/user_doc_cache.dart';
import '../ListView/get_started_cards.dart';
import '../ListView/donation_item_card.dart';
import '../ListView/urgent_blood_request_card.dart';
import '../ListView/item_request_card.dart';

// ─── Compact stats banner shown at top of home feed ───────────────────────────
class _StatsBanner extends ConsumerWidget {
  const _StatsBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(platformStatsProvider);
    return stats.when(
      data: (s) => Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF43A047), Color(0xFF66BB6A)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _StatItem(label: 'Donations', value: s.totalDonations),
            _StatDivider(),
            _StatItem(label: 'Blood Req.', value: s.bloodRequests),
            _StatDivider(),
            _StatItem(label: 'Received Items', value: s.itemsReceived),
          ],
        ),
      ),
      loading: () => const SizedBox(height: 60),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final int value;
  const _StatItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _formatCount(value),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withOpacity(0.7),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  String _formatCount(int n) {
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }
}

class _StatDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 60, color: Colors.white.withOpacity(0.15));
  }
}

/// Home screen list content with real-time Firestore streams
///
/// Uses StreamBuilder with Riverpod providers for real-time updates
/// instead of cached Future-based API calls
class HomeListContent extends ConsumerWidget {
  const HomeListContent({
    super.key,
    required this.lat,
    required this.lng,
    this.searchQuery,
  });

  final double lat;
  final double lng;
  final String? searchQuery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUserId = ref.watch(userIdProvider);

    return RefreshIndicator(
      onRefresh: () async {
        // Trigger refresh via Riverpod provider
        ref.read(donationRefreshProvider.notifier).refresh();
      },
      child: searchQuery != null && searchQuery!.isNotEmpty
          ? _buildSearchResults(context, ref, currentUserId)
          : _buildCategoryLists(context, ref, currentUserId),
    );
  }

  Widget _buildCategoryLists(
    BuildContext context,
    WidgetRef ref,
    String? currentUserId,
  ) {
    final coords = (lat: lat, lng: lng);
    final getStartedAsync = ref.watch(getStartedNotifierProvider);

    return ListView(
      children: [
        // ── Stats banner ──────────────────────────────
        const _StatsBanner(),

        // Get Started section - only show for first-time users
        getStartedAsync.when(
          data: (hasSeen) {
            if (hasSeen) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: Text(
                    "Get Started",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF1A1C1E),
                    ),
                  ),
                ),
                const GetStartedCards(),
                const SizedBox(height: 8),
                // Dismiss button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextButton.icon(
                    onPressed: () {
                      ref
                          .read(getStartedNotifierProvider.notifier)
                          .markAsSeen();
                    },
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text("Dismiss"),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.grey[600],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
          loading: () => const SizedBox.shrink(),
          error: (_, __) => const SizedBox.shrink(),
        ),

        // ── SECTION 1: Blood ─────────────────────────
        _buildSectionHeader(
          "Urgent Blood Requests",
          icon: Icons.water_drop_outlined,
          iconBgColor: const Color(0xFFFDECEA),
          iconColor: const Color(0xFFE57373),
          onSeeAll: () => _navigateToViewAll(context, "All Blood Requests", "blood"),
        ),
        _buildBloodRequestsSection(context, ref, coords, currentUserId),

        // ── SECTION 2: Donations ──────────────────────
        _buildSectionHeader(
          "Food",
          icon: Icons.restaurant,
          iconBgColor: const Color(0xFFFFF3E0),
          iconColor: const Color(0xFFFF9800),
          onSeeAll: () => _navigateToViewAll(context, "All Food", "food"),
        ),
        _buildFoodDonationsSection(ref, coords, currentUserId),

        _buildSectionHeader(
          "Appliances",
          icon: Icons.tv,
          iconBgColor: const Color(0xFFE3F2FD),
          iconColor: const Color(0xFF2196F3),
          onSeeAll: () => _navigateToViewAll(context, "Appliances", "appliances"),
        ),
        _buildStreamSection(ref.watch(refreshableAppliancesProvider(coords)), currentUserId),

        _buildSectionHeader(
          "Stationery",
          icon: Icons.book,
          iconBgColor: const Color(0xFFF3E5F5),
          iconColor: const Color(0xFF9C27B0),
          onSeeAll: () => _navigateToViewAll(context, "Stationery", "stationery"),
        ),
        _buildStreamSection(ref.watch(refreshableStationeryProvider(coords)), currentUserId),

        _buildSectionHeader(
          "Clothes",
          icon: Icons.checkroom,
          iconBgColor: const Color(0xFFE0F2F1),
          iconColor: const Color(0xFF009688),
          onSeeAll: () => _navigateToViewAll(context, "Clothes", "clothes"),
        ),
        _buildStreamSection(ref.watch(refreshableClothesProvider(coords)), currentUserId),

        _buildSectionHeader(
          "Toys & Games",
          icon: Icons.toys,
          iconBgColor: const Color(0xFFFCE4EC),
          iconColor: const Color(0xFFE91E63),
          onSeeAll: () => _navigateToViewAll(context, "Toys & Games", "toys_games"),
        ),
        _buildStreamSection(ref.watch(refreshableToysProvider(coords)), currentUserId),

        // ── SECTION 3: Requests ───────────────────────
        _buildSectionHeader(
          "Requests Nearby",
          icon: Icons.inventory_2_outlined,
          iconBgColor: const Color(0xFFE8F5E9),
          iconColor: const Color(0xFF4CAF50),
          onSeeAll: () => _navigateToViewAll(context, "All Item Requests", "requests"),
        ),
        _buildItemRequestsSection(ref, coords, currentUserId),

        const SizedBox(height: 100),
      ],
    );
  }

  /// Build blood requests section — horizontal slider with up to 4 cards
  Widget _buildBloodRequestsSection(
    BuildContext context,
    WidgetRef ref,
    ({double lat, double lng}) coords,
    String? currentUserId,
  ) {
    final bloodStream = ref.watch(refreshableBloodRequestsProvider(coords));

    return bloodStream.when(
      data: (items) {
        final sortedItems = _applySorting(items);

        if (sortedItems.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              "No urgent requests in your immediate area",
              style: TextStyle(color: Colors.grey, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          );
        }

        // Show up to 4 cards in a horizontal slider
        final visibleItems = sortedItems.take(4).toList();
        final cardWidth = MediaQuery.of(context).size.width - 48;

        return SizedBox(
          height: 130,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: visibleItems.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = visibleItems[index];
              final isPostedByMe =
                  currentUserId != null &&
                  (item['donorId'] == currentUserId ||
                      item['userId'] == currentUserId);
              return SizedBox(
                width: cardWidth,
                child: InkWell(
                  onTap: () => context.goToDonationDetail(item),
                  borderRadius: BorderRadius.circular(12),
                  child: UrgentBloodRequestCard(
                    donation: item,
                    isPostedByMe: isPostedByMe,
                  ),
                ),
              );
            },
          ),
        );
      },
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, stack) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          "Failed to load blood requests: $error",
          style: const TextStyle(color: Colors.grey, fontSize: 12),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  /// Build food donations section with real-time stream
  Widget _buildFoodDonationsSection(
    WidgetRef ref,
    ({double lat, double lng}) coords,
    String? currentUserId,
  ) {
    final foodStream = ref.watch(refreshableFoodDonationsProvider(coords));

    return foodStream.when(
      data: (items) =>
          _buildCategoryList(items, limit: 5, currentUserId: currentUserId),
      loading: () => const SizedBox(
        height: 100,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => const SizedBox(
        height: 100,
        child: Center(child: Text("No food donations nearby")),
      ),
    );
  }

  Widget _buildStreamSection(
    AsyncValue<List<Map<String, dynamic>>> stream,
    String? currentUserId,
  ) {
    return stream.when(
      data: (items) => items.isEmpty
          ? const SizedBox(
              height: 80,
              child: Center(
                child: Text("Nothing here yet",
                    style: TextStyle(color: Colors.grey, fontSize: 13)),
              ),
            )
          : _buildCategoryList(items, limit: 5, currentUserId: currentUserId),
      loading: () => const SizedBox(
        height: 100,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const SizedBox(
        height: 80,
        child: Center(child: Text("No items nearby", style: TextStyle(color: Colors.grey, fontSize: 13))),
      ),
    );
  }

  /// Build item requests section with API provider
  Widget _buildItemRequestsSection(
    WidgetRef ref,
    ({double lat, double lng}) coords,
    String? currentUserId,
  ) {
    final requestsFuture = ref.watch(refreshableItemRequestsProvider(coords));

    return requestsFuture.when(
      data: (items) =>
          _buildCategoryList(items, limit: 5, currentUserId: currentUserId, isRequest: true),
      loading: () => const SizedBox(
        height: 100,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) {
        debugPrint("GIVELOCALLY_DEBUG: Failed to load item requests: $error\n$stack");
        return SizedBox(
          height: 100,
          child: Center(
            child: Text(
              "Failed to load item requests: $error",
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
          ),
        );
      },
    );
  }

  /// Build search results (uses API for fuzzy search)
  Widget _buildSearchResults(
    BuildContext context,
    WidgetRef ref,
    String? currentUserId,
  ) {
    // Search still uses API for fuzzy matching
    final searchFuture = ref
        .read(apiServiceProvider)
        .searchDonations(
          searchQuery: searchQuery,
          lat: lat,
          lng: lng,
          limit: 20,
        );

    return FutureBuilder<List<dynamic>>(
      future: searchFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text("Error searching: ${snapshot.error}"));
        }

        final rawItems = snapshot.data ?? [];
        final items = _applySorting(rawItems.cast<Map<String, dynamic>>());

        if (items.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32.0),
              child: Text(
                "No donations found matching your search.",
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final isPostedByMe =
                currentUserId != null &&
                (item['donorId'] == currentUserId ||
                    item['userId'] == currentUserId);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: _buildSearchResultItem(context, item, isPostedByMe),
            );
          },
        );
      },
    );
  }

  Widget _buildSearchResultItem(
    BuildContext context,
    dynamic item,
    bool isPostedByMe,
  ) {
    final donorName =
        item['donor_name'] ??
        item['donorName'] ??
        item['userName'] ??
        item['username'] ??
        "Donor";

    final String? statusRaw = item['status']?.toString().toLowerCase();
    final bool isReserved = statusRaw == 'reserved' ||
        statusRaw == 'pending_pickup' ||
        statusRaw == 'payment_authorized';

    return InkWell(
      onTap: () => context.goToDonationDetail(item),
      child: Opacity(
        opacity: isReserved ? 0.7 : 1.0,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isReserved ? const Color(0xFFF5F5F5) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: isReserved ? Border.all(color: Colors.grey.shade300) : null,
            boxShadow: [
              if (!isReserved)
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Row(
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Builder(builder: (_) {
                      final url = _firstImageUrl(item);
                      if (url.isNotEmpty) {
                        return CachedNetworkImage(
                          imageUrl: url,
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => _categoryPlaceholder(item['category'], 80),
                        );
                      }
                      return _categoryPlaceholder(item['category'], 80);
                    }),
                  ),
                  if (isReserved)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.4),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Center(
                          child: Icon(Icons.lock_outline, color: Colors.white, size: 24),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['title'] ?? "No Title",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isReserved ? Colors.grey.shade600 : Colors.black,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "${item['category'] ?? 'Other'} • $donorName",
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    if (isReserved)
                      Text(
                        "Reserved",
                        style: TextStyle(
                          color: Colors.orange.shade700,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      )
                    else if (item['distance'] != null)
                      Text(
                        _formatDistance(item['distance']),
                        style: const TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (isPostedByMe)
                const Chip(
                  label: Text(
                    "Mine",
                    style: TextStyle(fontSize: 10, color: Colors.white),
                  ),
                  backgroundColor: Colors.blue,
                  padding: EdgeInsets.zero,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Build horizontal category list with donation cards
  Widget _buildCategoryList(
    List<Map<String, dynamic>> items, {
    required int limit,
    required String? currentUserId,
    bool isRequest = false,
  }) {
    if (items.isEmpty) {
      return SizedBox(
        height: 100,
        child: Center(
          child: Text(
            isRequest ? "No item requests nearby" : "No items nearby",
            style: const TextStyle(color: Colors.grey, fontSize: 14),
          ),
        ),
      );
    }

    final sortedItems = _applySorting(items);
    final displayItems = sortedItems.take(limit).toList();

    Widget buildCard(BuildContext context, int index, Map<String, dynamic> item) {
      final isPostedByMe =
          currentUserId != null &&
          (item['donorId'] == currentUserId || item['userId'] == currentUserId);

      if (isRequest) {
        final String requesterId = item['userId'] ??
            item['user_id'] ??
            item['donorId'] ??
            item['donor_id'] ??
            item['requesterId'] ??
            item['requester_id'] ??
            item['creatorId'] ??
            item['creator_id'] ??
            '';

        return FutureBuilder<DocumentSnapshot?>(
          future: UserDocCache.get(requesterId),
          builder: (context, snapshot) {
            String displayName = "Requester";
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

            return ItemRequestCard(
              key: ValueKey(item['id'] ?? item['requestId'] ?? index.toString()),
              title: item['item_name'] ?? item['title'] ?? "Request",
              category: item['category'] ?? "Other",
              distance: _formatDistance(item['distance_km'] ?? item['distance']),
              requesterName: displayName,
              onTap: () {
                final requestItem = Map<String, dynamic>.from(item);
                requestItem['title'] = item['item_name'] ?? item['title'] ?? "Request";
                requestItem['description'] = item['reason'] ?? item['description'] ?? "";
                requestItem['condition'] = item['desired_condition'] ?? item['condition'] ?? "Requested";
                requestItem['quantity'] = item['quantity'] ?? 1;
                requestItem['id'] = item['id'] ?? item['requestId'];
                requestItem['isRequest'] = true;
                context.goToDonationDetail(requestItem);
              },
            );
          },
        );
      }

      final String? inlineName = _firstNonEmpty([
        item['donor_name'],
        item['donorName'],
        item['userName'],
        item['username'],
        item['name'],
      ]);
      final String donorId = item['donorId'] ?? item['donor_id'] ?? item['userId'] ?? '';

      final String? statusRaw = item['status']?.toString().toLowerCase();
      final bool isReserved = statusRaw == 'reserved' ||
          statusRaw == 'pending_pickup' ||
          statusRaw == 'payment_authorized';

      // If name is not inline, resolve from Firestore using donorId
      if (inlineName == null && donorId.isNotEmpty) {
        return FutureBuilder<DocumentSnapshot?>(
          future: UserDocCache.get(donorId),
          builder: (context, snapshot) {
            String resolvedName = '';
            if (snapshot.hasData && snapshot.data != null && snapshot.data!.exists) {
              final data = snapshot.data!.data() as Map<String, dynamic>?;
              resolvedName = _firstNonEmpty([
                data?['name'],
                data?['userName'],
                data?['username'],
                data?['displayName'],
              ]) ?? '';
            }
            return DonationItemCard(
              key: ValueKey(item['id'] ?? item['requestId'] ?? index.toString()),
              title: item['title'] ?? "Item",
              category: item['category'] ?? "Other",
              distance: _formatDistance(item['distance_km'] ?? item['distance']),
              donorName: resolvedName,
              imageUrl: _firstImageUrl(item),
              isPostedByMe: isPostedByMe,
              isReserved: isReserved,
              createdAt: item['created_at'] ?? item['createdAt'],
              onTap: () => context.goToDonationDetail(item),
            );
          },
        );
      }

      return DonationItemCard(
        key: ValueKey(item['id'] ?? item['requestId'] ?? index.toString()),
        title: item['title'] ?? "Item",
        category: item['category'] ?? "Other",
        distance: _formatDistance(item['distance_km'] ?? item['distance']),
        donorName: inlineName ?? '',
        imageUrl: _firstImageUrl(item),
        isPostedByMe: isPostedByMe,
        isReserved: isReserved,
        createdAt: item['created_at'] ?? item['createdAt'],
        onTap: () {
          context.goToDonationDetail(item);
        },
      );
    }

    if (isRequest) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: displayItems.asMap().entries.map((entry) {
            return Builder(
              builder: (context) => buildCard(context, entry.key, entry.value),
            );
          }).toList(),
        ),
      );
    }

    return SizedBox(
      height: 255,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(left: 16),
        itemCount: displayItems.length,
        itemBuilder: (context, index) {
          return buildCard(context, index, displayItems[index]);
        },
      ),
    );
  }

  /// Sort items: active first, then newest first within each group
  List<Map<String, dynamic>> _applySorting(List<Map<String, dynamic>> items) {
    final sortedItems = List<Map<String, dynamic>>.from(items);
    sortedItems.sort((a, b) {
      final aIsActive = (a['status'] ?? '').toString().toLowerCase() == 'active';
      final bIsActive = (b['status'] ?? '').toString().toLowerCase() == 'active';
      if (aIsActive != bIsActive) return aIsActive ? -1 : 1;
      // Within same status group — newest first
      return _extractDateTime(b).compareTo(_extractDateTime(a));
    });
    return sortedItems;
  }

  DateTime _extractDateTime(Map<String, dynamic> item) {
    final dateData =
        item['createdAt'] ??
        item['created_at'] ??
        item['timestamp'] ??
        (item['pickup_window'] != null
            ? item['pickup_window']['start_date']
            : null);

    if (dateData == null) return DateTime(2000);

    if (dateData is Map) {
      final seconds = dateData['_seconds'] ?? dateData['seconds'] ?? 0;
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    }

    if (dateData is int) {
      if (dateData < 10000000000) {
        return DateTime.fromMillisecondsSinceEpoch(dateData * 1000);
      }
      return DateTime.fromMillisecondsSinceEpoch(dateData);
    }

    if (dateData is String) {
      return DateTime.tryParse(dateData) ?? DateTime(2000);
    }

    return DateTime(2000);
  }

  String _formatDistance(dynamic value) {
    if (value == null) return "";
    if (value is num) {
      if (value < 1) {
        return "${(value * 1000).toInt()}m";
      }
      return "${value.toStringAsFixed(1)}km";
    }
    // Try to parse string
    final numValue = double.tryParse(value.toString());
    if (numValue != null) {
      if (numValue < 1) {
        return "${(numValue * 1000).toInt()}m";
      }
      return "${numValue.toStringAsFixed(1)}km";
    }
    return "";
  }

  Widget _categoryPlaceholder(dynamic category, double size) {
    final cat = category?.toString() ?? '';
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
      width: size,
      height: size,
      color: color.withOpacity(0.07),
      child: Center(child: Icon(icon, color: color.withOpacity(0.35), size: size * 0.4)),
    );
  }

  String _firstImageUrl(Map<String, dynamic> item) {
    final raw = item['images'];
    if (raw is List) {
      for (final e in raw) {
        final s = e?.toString() ?? '';
        if (s.startsWith('http')) return s;
      }
    }
    return '';
  }

  void _navigateToViewAll(
    BuildContext context,
    String title,
    String cat, {
    List<String>? list,
  }) {
    context.goToViewAll(
      title: title,
      category: cat,
      categories: list,
      lat: lat,
      lng: lng,
    );
  }

  /// Returns the first non-null non-empty string from a list, or null
  String? _firstNonEmpty(List<dynamic?> values) {
    for (final v in values) {
      if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
    }
    return null;
  }

  Widget _buildSectionHeader(
    String title, {
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    VoidCallback? onSeeAll,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ),
          if (onSeeAll != null)
            InkWell(
              onTap: onSeeAll,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Text(
                      "See all",
                      style: TextStyle(
                        color: Color(0xFF2E7D32),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right,
                      color: Color(0xFF2E7D32),
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Provider for ApiService
final apiServiceProvider = Provider<ApiService>((ref) => ApiService());
