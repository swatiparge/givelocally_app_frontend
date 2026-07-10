import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'pickup_code_screen.dart';
import '../chat/chat_screen.dart';

class ReceivedItemsScreen extends ConsumerStatefulWidget {
  const ReceivedItemsScreen({super.key});

  @override
  ConsumerState<ReceivedItemsScreen> createState() =>
      _ReceivedItemsScreenState();
}

class _ReceivedItemsScreenState extends ConsumerState<ReceivedItemsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();

  late Future<List<dynamic>> _pendingItemsFuture;
  late Future<List<dynamic>> _completedItemsFuture;

  String _selectedCategory = 'All';
  String _selectedDistance = 'All';

  final List<String> _categories = [
    'All',
    'Food',
    'Appliances',
    'Blood',
    'Stationery',
  ];

  final List<String> _distances = [
    'All',
    'Within 1 km',
    'Within 3 km',
    'Within 5 km',
  ];

  @override
  void initState() {
    super.initState();
    debugPrint("DEBUG: ReceivedItemsScreen initState called");
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  void _loadData() {
    debugPrint("DEBUG: ReceivedItemsScreen _loadData() triggered");
    _pendingItemsFuture = _apiService.getReceivedItems("pending");
    _completedItemsFuture = _apiService.getReceivedItems("completed");
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showFilterSheet() {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter modalState) {
            return Container(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Filters",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 24),
                  _buildDropdown(_categories, _selectedCategory, "Category", (
                    val,
                  ) {
                    modalState(() => _selectedCategory = val!);
                  }),
                  const SizedBox(height: 16),
                  _buildDropdown(_distances, _selectedDistance, "Distance", (
                    val,
                  ) {
                    modalState(() => _selectedDistance = val!);
                  }),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      backgroundColor: Colors.green,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      setState(() {});
                      Navigator.pop(context);
                    },
                    child: const Text(
                      "Apply Filters",
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDropdown(
    List<String> items,
    String selected,
    String placeholder,
    ValueChanged<String?> onChanged,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selected == 'All' ? null : selected,
          hint: Text(placeholder, style: const TextStyle(color: Colors.grey)),
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down, size: 20),
          style: const TextStyle(
            color: Color(0xFF495057),
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
          onChanged: onChanged,
          items: items.map((String value) {
            return DropdownMenuItem<String>(value: value, child: Text(value));
          }).toList(),
        ),
      ),
    );
  }

  List<dynamic> _filterByCategory(List<dynamic> items) {
    var filtered = items;

    // Filter by category
    if (_selectedCategory != 'All') {
      filtered = filtered.where((item) {
        final category = (item['category'] ?? '').toString().toLowerCase();
        return category == _selectedCategory.toLowerCase();
      }).toList();
    }

    // Filter by distance
    if (_selectedDistance != 'All') {
      double maxDist = 1.0;
      if (_selectedDistance.contains('3')) maxDist = 3.0;
      if (_selectedDistance.contains('5')) maxDist = 5.0;

      filtered = filtered.where((item) {
        final dist =
            double.tryParse(item['distance']?.toString() ?? '0') ?? 0.0;
        return dist <= maxDist;
      }).toList();
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    // Fallback to FirebaseAuth if Riverpod provider is slow/null
    final uid = ref.watch(userIdProvider) ?? FirebaseAuth.instance.currentUser?.uid;

    debugPrint("DEBUG: ReceivedItemsScreen build() called. User ID: $uid");

    return Scaffold(
      backgroundColor: const Color(0xFFF2F4F2),
      appBar: AppBar(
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
              child: const Icon(Icons.arrow_back, color: Colors.black, size: 20),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Received Items",
              style: TextStyle(
                color: Color(0xFF1A1C1E),
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              "Track your claimed donations",
              style: TextStyle(
                color: Colors.blueGrey.shade400,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20.0, top: 8, bottom: 8),
            child: InkWell(
              onTap: _showFilterSheet,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4F2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.tune, color: Color(0xFF4B5563), size: 20),
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF1A1C1E),
          unselectedLabelColor: const Color(0xFF9CA3AF),
          indicatorColor: const Color(0xFF275C42),
          indicatorWeight: 3,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text("Pending"),
                  const SizedBox(width: 8),
                  _buildCountBadge(_pendingItemsFuture, true),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text("Received"),
                  const SizedBox(width: 8),
                  _buildCountBadge(_completedItemsFuture, false),
                ],
              ),
            ),
          ],
        ),
      ),
      body: uid == null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  const Text("Waiting for authentication..."),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                         _loadData();
                      });
                    },
                    child: const Text("Retry"),
                  ),
                ],
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildApiTransactionList(_pendingItemsFuture, "pending"),
                _buildApiTransactionList(_completedItemsFuture, "completed"),
              ],
            ),
    );
  }

  Widget _buildCountBadge(Future<List<dynamic>> future, bool isPending) {
    return FutureBuilder<List<dynamic>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            width: 10,
            height: 10,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Color(0xFF275C42),
            ),
          );
        }
        var items = snapshot.data ?? [];
        // Apply category filter to count
        items = _filterByCategory(items);
        final count = items.length;
        if (count == 0) return const SizedBox.shrink();
        
        bool isSelected = false;
        if ((isPending && _tabController.index == 0) || (!isPending && _tabController.index == 1)) {
          isSelected = true;
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF275C42) : const Color(0xFFE5E7EB),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            count.toString(),
            style: TextStyle(
              color: isSelected ? Colors.white : const Color(0xFF6B7280),
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      },
    );
  }

  Widget _buildApiTransactionList(Future<List<dynamic>> future, String tab) {
    return FutureBuilder<List<dynamic>>(
      future: future,
      builder: (context, snapshot) {
        debugPrint(
          "DEBUG: FutureBuilder($tab) state: ${snapshot.connectionState}",
        );

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          debugPrint("DEBUG: FutureBuilder($tab) error: ${snapshot.error}");
          return Center(child: Text("Error loading items: ${snapshot.error}"));
        }

        var items = snapshot.data ?? [];

        // Apply category filter
        items = _filterByCategory(items);

        debugPrint("DEBUG: FutureBuilder($tab) items count: ${items.length}");

        if (items.isEmpty) {
          return _buildEmptyState(tab);
        }

        return RefreshIndicator(
          onRefresh: () async {
            debugPrint("DEBUG: Manual refresh triggered for $tab");
            setState(() {
              _loadData();
            });
          },
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 16),
            itemBuilder: (context, index) {
              final data = items[index] as Map<String, dynamic>;
              return _buildItemCard(data, tab == 'pending');
            },
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(String tab) {
    String title = tab == 'pending'
        ? "No pending pickups"
        : "No items received yet";
    String subtitle = tab == 'pending'
        ? "Items you've reserved will appear here."
        : "Your completed pickups will be listed here.";

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            tab == 'pending'
                ? Icons.shopping_bag_outlined
                : Icons.archive_outlined,
            size: 80,
            color: Colors.grey.shade300,
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1A1C1E),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.grey, fontSize: 14),
          ),
        ],
      ),
    );
  }

  String _formatPickupTime(dynamic timeData) {
    if (timeData == null) return "Today, 6:00 PM";
    try {
      if (timeData is String) return timeData;
      // Handle timestamp if needed
      return "Today, 6:00 PM";
    } catch (e) {
      return "Today, 6:00 PM";
    }
  }

  Widget _buildItemCard(Map<String, dynamic> data, bool isPending) {
    final title = data['donationTitle'] ?? data['title'] ?? "Item";

    final donorName =
        data['donor_name'] ??
        data['donorName'] ??
        data['userName'] ??
        data['username'] ??
        "Donor";

    final donorId = data['donorId'] ?? data['donor_id'] ?? data['userId'];
    final donorPhoto = data['donorPhotoUrl'] ?? data['donor_image'] ?? "";

    // Try multiple image field names - check for 'images' array first
    String imageUrl = "";
    final imagesArray = data['images'] ?? data['donationImages'];
    if (imagesArray is List && imagesArray.isNotEmpty) {
      imageUrl = imagesArray[0]?.toString() ?? "";
    }
    if (imageUrl.isEmpty) {
      imageUrl =
          data['donationImage']?.toString() ??
          data['image']?.toString() ??
          data['donation_image']?.toString() ??
          data['itemImage']?.toString() ??
          "";
    }

    // Extract transaction ID - CRITICAL for fetching pickup code
    final transactionId =
        data['id'] ??
        data['transactionId'] ??
        data['transaction_id'] ??
        data['documentId'];

    if (kDebugMode) {
      debugPrint("DEBUG: Transaction ID: $transactionId");
    }

    // Status handling based on screenshot
    final rawStatus =
        data['status']?.toString().toUpperCase() ??
        (isPending ? "WAITING PICKUP" : "COMPLETED");
    final statusLabel = rawStatus == "RESERVED" ? "RESERVED" : rawStatus;

    final statusColor = (statusLabel == "WAITING PICKUP")
        ? const Color(0xFFFFF3E0)
        : (statusLabel == "RESERVED"
              ? const Color(0xFFE8EAF6)
              : const Color(0xFFE8F5E9));
    final statusTextColor = (statusLabel == "WAITING PICKUP")
        ? const Color(0xFFE65100)
        : (statusLabel == "RESERVED"
              ? const Color(0xFF3F51B5)
              : const Color(0xFF2E7D32));

    final pickupTime = _formatPickupTime(data['pickupTime']);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border(
          top: BorderSide(color: const Color(0xFF1E4B33), width: 6),
        ),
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
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Item Image
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: imageUrl.isNotEmpty && imageUrl.startsWith('http')
                      ? CachedNetworkImage(
                          imageUrl: imageUrl,
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                          memCacheWidth: 160,
                          errorWidget: (context, error, stackTrace) =>
                              _buildImagePlaceholder(data['category']),
                        )
                      : _buildImagePlaceholder(data['category']),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE6F4EA),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.bolt, color: Color(0xFF2D8C50), size: 12),
                                const SizedBox(width: 4),
                                Text(
                                  (data['category'] ?? "Others").toString().toUpperCase(),
                                  style: const TextStyle(
                                    color: Color(0xFF2D8C50),
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3E8FF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              statusLabel,
                              style: const TextStyle(
                                color: Color(0xFF9333EA),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          color: Color(0xFF1A1C1E),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 14,
                            color: Color(0xFF2D8C50),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            "Pickup: $pickupTime",
                            style: const TextStyle(
                              color: Color(0xFF6B7280),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: const Color(0xFF275C42),
                            backgroundImage:
                                donorPhoto.isNotEmpty &&
                                    donorPhoto.startsWith('http')
                                ? NetworkImage(donorPhoto)
                                : null,
                            child:
                                (donorPhoto.isEmpty ||
                                    !donorPhoto.startsWith('http'))
                                ? const Icon(Icons.person, size: 14, color: Colors.white)
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "Gifted by $donorName",
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF275C42),
                              fontWeight: FontWeight.w600,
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
          const Divider(height: 1, color: Color(0xFFF1F1F1)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Chat Button
                Expanded(
                  flex: 1,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      final chatDonationId =
                          data['donationId'] ?? data['donation_id'] ?? data['id'];

                      if (chatDonationId == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              "Cannot open chat - missing donation ID",
                            ),
                            backgroundColor: Colors.red,
                          ),
                        );
                        return;
                      }

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChatScreen(
                            donationId: chatDonationId.toString(),
                            itemName: title,
                            itemImage: imageUrl,
                            requesterId: donorId?.toString(),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.chat_bubble_outline, size: 18, color: Color(0xFF275C42)),
                    label: const Text(
                      "Chat", 
                      style: TextStyle(
                        fontSize: 14, 
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF275C42),
                      )
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Color(0xFF275C42)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
                if (isPending) ...[
                  const SizedBox(width: 12),
                  // View Pickup Code Button
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final dataWithId = {
                          ...data,
                          'donationId': transactionId,
                        };
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                PickupCodeScreen(initialData: dataWithId),
                          ),
                        ).then((_) {
                          setState(() {
                            _loadData();
                          });
                        });
                      },
                      icon: const Icon(Icons.qr_code, size: 18),
                      label: const Text(
                        "View Pickup Code",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF275C42),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryIcon(dynamic category, {String? imageUrl}) {
    // If valid image URL exists, show the image
    if (imageUrl != null &&
        imageUrl.isNotEmpty &&
        imageUrl.startsWith('http')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: CachedNetworkImage(
          imageUrl: imageUrl,
          width: 32,
          height: 32,
          fit: BoxFit.cover,
          memCacheWidth: 64,
          errorWidget: (_, __, ___) => _buildFallbackIcon(category),
        ),
      );
    }

    return _buildFallbackIcon(category);
  }

  Widget _buildFallbackIcon(dynamic category) {
    IconData iconData = Icons.inventory_2;
    Color color = Colors.blue;

    final cat = category?.toString().toLowerCase() ?? "";
    if (cat.contains('chair') || cat.contains('furniture')) {
      iconData = Icons.chair;
      color = Colors.indigo;
    } else if (cat.contains('mixer') || cat.contains('appliance')) {
      iconData = Icons.blender;
      color = Colors.redAccent;
    } else if (cat.contains('book') || cat.contains('prep')) {
      iconData = Icons.menu_book;
      color = Colors.green;
    }

    return Icon(iconData, color: color, size: 32);
  }

  Widget _buildImagePlaceholder(dynamic category) {
    IconData iconData = Icons.inventory_2;
    Color bgColor = const Color(0xFFE3F2FD);
    Color iconColor = Colors.blue;

    final cat = category?.toString().toLowerCase() ?? "";
    if (cat.contains('chair') || cat.contains('furniture')) {
      iconData = Icons.chair;
      bgColor = const Color(0xFFE8EAF6);
      iconColor = Colors.indigo;
    } else if (cat.contains('mixer') || cat.contains('appliance')) {
      iconData = Icons.blender;
      bgColor = const Color(0xFFFCE4EC);
      iconColor = Colors.redAccent;
    } else if (cat.contains('book') ||
        cat.contains('prep') ||
        cat.contains('stationery')) {
      iconData = Icons.menu_book;
      bgColor = const Color(0xFFE8F5E9);
      iconColor = Colors.green;
    } else if (cat.contains('food')) {
      iconData = Icons.restaurant;
      bgColor = const Color(0xFFFFF8E1);
      iconColor = Colors.orange;
    } else if (cat.contains('blood')) {
      iconData = Icons.bloodtype;
      bgColor = const Color(0xFFFFEBEE);
      iconColor = Colors.red;
    }

    return Container(
      width: 80,
      height: 80,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(iconData, color: iconColor, size: 36),
    );
  }
}
