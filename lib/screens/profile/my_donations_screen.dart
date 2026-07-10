import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/auth_provider.dart';
import 'package:intl/intl.dart';
import 'complete_pickup_screen.dart';
import '../home/donation_detail_screen.dart';
import '../donation/food_donation_screen.dart';
import '../donation/appliances_donation_screen.dart';

class MyDonationsScreen extends ConsumerStatefulWidget {
  const MyDonationsScreen({super.key});

  @override
  ConsumerState<MyDonationsScreen> createState() => _MyDonationsScreenState();
}

class _MyDonationsScreenState extends ConsumerState<MyDonationsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedCategory = 'All';
  String _selectedDistance = 'Any Distance';

  final List<String> _categories = [
    'All',
    'Food',
    'Appliances',
    'Blood',
    'Stationery',
    'Toys',
    'Clothes',
  ];
  final List<String> _distances = [
    'Any Distance',
    '< 1 km',
    '< 5 km',
    '< 10 km',
    '< 25 km',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Stream<QuerySnapshot> _getFilteredStream(
    String uid, {
    required bool isActive,
  }) {
    Query query = FirebaseFirestore.instance
        .collection('donations')
        .where('donorId', isEqualTo: uid);

    if (isActive) {
      // Show only active and reserved donations in the Active tab
      query = query.where('status', whereIn: ['active', 'reserved']);
    } else {
      // Show completed donations in the Completed tab
      query = query.where('status', isEqualTo: 'completed');
    }

    if (_selectedCategory != 'All') {
      query = query.where(
        'category',
        isEqualTo: _selectedCategory.toLowerCase(),
      );
    }

    return query.orderBy('created_at', descending: true).snapshots();
  }

  List<QueryDocumentSnapshot> _filterByDistance(
    List<QueryDocumentSnapshot> docs,
  ) {
    if (_selectedDistance == 'Any Distance') return docs;
    
    double maxDist = 25.0; // default for 25 km
    if (_selectedDistance == '< 1 km') maxDist = 1.0;
    else if (_selectedDistance == '< 5 km') maxDist = 5.0;
    else if (_selectedDistance == '< 10 km') maxDist = 10.0;
    else if (_selectedDistance == '< 25 km') maxDist = 25.0;

    return docs.where((doc) {
      final data = doc.data() as Map<String, dynamic>;
      final dist = double.tryParse(data['distance']?.toString() ?? '0') ?? 0.0;
      return dist <= maxDist;
    }).toList();
  }

  void _showDeleteDialog(Map<String, dynamic> item) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Remove Donation?"),
        content: Text(
          'Are you sure you want to remove "${item['title'] ?? 'this item'}"? This will mark it as expired and hide it from the feed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(context);
              await _deleteDonation(item['id']);
            },
            child: const Text("Remove", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteDonation(String? donationId) async {
    if (donationId == null) return;

    try {
      // Update donation status to "expired" instead of deleting
      // (Firestore security rules don't allow client-side delete)
      await FirebaseFirestore.instance
          .collection('donations')
          .doc(donationId)
          .update({'status': 'expired', 'expires_at': Timestamp.now()});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Donation removed successfully"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to remove donation: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _navigateToEdit(Map<String, dynamic> item) {
    final category = (item['category'] ?? '').toString().toLowerCase();
    final donationId = item['id']?.toString();

    if (donationId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Cannot edit: Donation ID not found")),
      );
      return;
    }

    // Navigate to appropriate edit screen based on category
    switch (category) {
      case 'food':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => FoodDonationScreen(
              donationId: donationId,
              existingDonation: item,
            ),
          ),
        );
        break;
      case 'appliances':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AppliancesDonationScreen(
              donationId: donationId,
              existingDonation: item,
            ),
          ),
        );
        break;
      default:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Editing not supported for $category donations yet"),
          ),
        );
    }
  }

  void _showFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter modalState) {
            return Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Filters",
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1A1C1E)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Narrow down your donations",
                            style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2F4F2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    "CATEGORY",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1.2),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _categories.map((c) => _buildCategoryPill(c, _selectedCategory == c, (val) {
                      modalState(() => _selectedCategory = val);
                    })).toList(),
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    "DISTANCE",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1.2),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _distances.map((d) => _buildDistancePill(d, _selectedDistance == d, (val) {
                      modalState(() => _selectedDistance = val);
                    })).toList(),
                  ),
                  const SizedBox(height: 40),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 56),
                      backgroundColor: const Color(0xFF1E4B33),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: () {
                      setState(() {});
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.check, size: 20),
                    label: const Text(
                      "Apply Filters",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCategoryPill(String category, bool isSelected, Function(String) onTap) {
    Color bgColor;
    Color textColor;
    IconData icon;
    
    if (isSelected) {
      bgColor = const Color(0xFF2D8C50);
      textColor = Colors.white;
      icon = Icons.inventory_2; // fallback
      switch (category) {
        case 'Food': icon = Icons.restaurant; break;
        case 'Appliances': icon = Icons.bolt; break;
        case 'Blood': icon = Icons.water_drop; break;
        case 'Stationery': icon = Icons.menu_book; break;
        case 'Toys': icon = Icons.sports_esports; break;
        case 'Clothes': icon = Icons.checkroom; break;
        case 'All': icon = Icons.inventory_2; break;
      }
    } else {
      switch (category) {
        case 'Food':
          bgColor = const Color(0xFFFFFBEB);
          textColor = const Color(0xFFF59E0B);
          icon = Icons.restaurant;
          break;
        case 'Appliances':
          bgColor = const Color(0xFFEFF6FF);
          textColor = const Color(0xFF3B82F6);
          icon = Icons.bolt;
          break;
        case 'Blood':
          bgColor = const Color(0xFFFEF2F2);
          textColor = const Color(0xFFEF4444);
          icon = Icons.water_drop;
          break;
        case 'Stationery':
          bgColor = const Color(0xFFF5F3FF);
          textColor = const Color(0xFF8B5CF6);
          icon = Icons.menu_book;
          break;
        case 'Toys':
          bgColor = const Color(0xFFFDF2F8);
          textColor = const Color(0xFFEC4899);
          icon = Icons.sports_esports;
          break;
        case 'Clothes':
          bgColor = const Color(0xFFF0FDFA);
          textColor = const Color(0xFF14B8A6);
          icon = Icons.checkroom;
          break;
        case 'All':
        default:
          bgColor = const Color(0xFFF1F3F5);
          textColor = const Color(0xFF495057);
          icon = Icons.inventory_2;
      }
    }
    
    return GestureDetector(
      onTap: () => onTap(category),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: textColor),
            const SizedBox(width: 6),
            Text(
              category,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            if (isSelected) ...[
              const SizedBox(width: 4),
              const Icon(Icons.check, size: 16, color: Colors.white),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDistancePill(String distance, bool isSelected, Function(String) onTap) {
    final bgColor = isSelected ? const Color(0xFF1E4B33) : const Color(0xFFF2F9F2);
    final textColor = isSelected ? Colors.white : const Color(0xFF1E4B33);
    
    return GestureDetector(
      onTap: () => onTap(distance),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          distance,
          style: TextStyle(
            color: textColor,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(userIdProvider);

    if (uid == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('donations').where('donorId', isEqualTo: uid).snapshots(),
      builder: (context, snapshot) {
        int total = 0;
        int active = 0;
        int completed = 0;
        int totalRequests = 0;

        if (snapshot.hasData) {
          final docs = snapshot.data!.docs;
          total = docs.length;
          for (var doc in docs) {
            final data = doc.data() as Map<String, dynamic>;
            final status = data['status']?.toString() ?? '';
            if (status == 'active' || status == 'reserved') {
              active++;
              totalRequests += (data['requestCount'] as int? ?? 0);
            } else if (status == 'completed') {
              completed++;
            }
          }
        }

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
              "My Donations",
              style: TextStyle(
                color: Color(0xFF1A1C1E),
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              "$active active · $completed completed",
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
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(130),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildStatCard(
                        title: "TOTAL",
                        count: "$total",
                        icon: Icons.card_giftcard,
                        color: const Color(0xFF2D8C50),
                        bgColor: const Color(0xFFF2F9F2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStatCard(
                        title: "ACTIVE",
                        count: "$active",
                        icon: Icons.trending_up,
                        color: const Color(0xFF2563EB),
                        bgColor: const Color(0xFFEFF6FF),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStatCard(
                        title: "REQUESTS",
                        count: "$totalRequests",
                        icon: Icons.people_outline,
                        color: const Color(0xFFD97706),
                        bgColor: const Color(0xFFFFFBEB),
                      ),
                    ),
                  ],
                ),
              ),
              TabBar(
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
                        const Text("Active"),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Color(0xFF275C42),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            "$active",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text("Completed"),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Color(0xFFE5E7EB),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            "$completed",
                            style: const TextStyle(
                              color: Color(0xFF6B7280),
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      body: TabBarView(
              controller: _tabController,
              children: [
                _buildDonationList(uid, isActive: true),
                _buildDonationList(uid, isActive: false),
              ],
            ),
    );
      },
    );
  }

  Widget _buildStatCard({
    required String title,
    required String count,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            count,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1A1C1E),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDonationList(String uid, {required bool isActive}) {
    return StreamBuilder<QuerySnapshot>(
      stream: _getFilteredStream(uid, isActive: isActive),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          debugPrint("Firestore Error: ${snapshot.error}");
          return _buildErrorState();
        }

        var docs = snapshot.data?.docs ?? [];
        if (_selectedDistance != 'All') {
          docs = _filterByDistance(docs);
        }

        if (docs.isEmpty) {
          return _buildEmptyState(isActive: isActive);
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 16),
          itemBuilder: (context, index) {
            final doc = docs[index];
            // Create a mutable copy and add document ID
            final data = Map<String, dynamic>.from(
              doc.data() as Map<String, dynamic>,
            );
            data['id'] = doc.id;
            return _buildDonationItemCard(data);
          },
        );
      },
    );
  }



  Widget _buildEmptyState({required bool isActive}) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.search_off_rounded, size: 80, color: Colors.grey),
          const SizedBox(height: 16),
          Text(
            isActive ? "No active donations" : "No completed donations",
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            "Your donations will appear here.",
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24.0),
        child: Text(
          "Unable to load donations.",
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
      ),
    );
  }

  Widget _buildDonationItemCard(Map<String, dynamic> item) {
    final category = (item['category'] ?? '').toString().toLowerCase();
    final title = item['title'] ?? "Item";
    final status = (item['status'] ?? 'active').toString().toLowerCase();
    final timestamp = item['created_at'] as Timestamp?;

    String timeAgo = "Just now";
    if (timestamp != null) {
      final diff = DateTime.now().difference(timestamp.toDate());
      if (diff.inDays > 0) {
        timeAgo = "${diff.inDays}d ago";
      } else if (diff.inHours > 0) {
        timeAgo = "${diff.inHours}h ago";
      } else if (diff.inMinutes > 0) {
        timeAgo = "${diff.inMinutes}m ago";
      }
    }

    final requestCount = item['requestCount'] ?? 0;
    final reservedBy = item['reservedBy'] as Map?;

    Color categoryColor = const Color(0xFF1A1C1E);
    Color categoryBgColor = const Color(0xFFF1F3F5);
    IconData categoryIcon = Icons.inventory_2;
    
    switch (category) {
      case 'appliances':
        categoryColor = const Color(0xFF3B82F6);
        categoryBgColor = const Color(0xFFEFF6FF);
        categoryIcon = Icons.bolt;
        break;
      case 'toys':
        categoryColor = const Color(0xFFEC4899);
        categoryBgColor = const Color(0xFFFDF2F8);
        categoryIcon = Icons.sports_esports;
        break;
      case 'food':
        categoryColor = const Color(0xFFF59E0B);
        categoryBgColor = const Color(0xFFFFFBEB);
        categoryIcon = Icons.restaurant;
        break;
      case 'blood':
        categoryColor = const Color(0xFFEF4444);
        categoryBgColor = const Color(0xFFFEF2F2);
        categoryIcon = Icons.water_drop;
        break;
      case 'stationery':
        categoryColor = const Color(0xFF8B5CF6);
        categoryBgColor = const Color(0xFFF5F3FF);
        categoryIcon = Icons.menu_book;
        break;
    }

    return Container(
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
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCategoryIcon(category, itemData: item),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                                color: Color(0xFF1A1C1E),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildStatusBadge(status),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: categoryBgColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(categoryIcon, color: categoryColor, size: 12),
                            const SizedBox(width: 4),
                            Text(
                              category.toUpperCase(),
                              style: TextStyle(
                                color: categoryColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time,
                            size: 14,
                            color: Colors.grey.shade500,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            timeAgo,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade500,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Icon(
                            Icons.people_outline,
                            size: 14,
                            color: requestCount > 0 ? const Color(0xFF2D8C50) : Colors.grey.shade500,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "$requestCount request${requestCount != 1 ? 's' : ''}",
                            style: TextStyle(
                              fontSize: 13,
                              color: requestCount > 0 ? const Color(0xFF2D8C50) : Colors.grey.shade500,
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
                if (status == 'active')
                  Expanded(
                    flex: 3,
                    child: OutlinedButton.icon(
                      onPressed: () => _navigateToEdit(item),
                      icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF2D8C50)),
                      label: const Text(
                        "Edit",
                        style: TextStyle(
                          color: Color(0xFF2D8C50),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: Color(0xFF2D8C50), width: 1.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                if (status == 'active') const SizedBox(width: 12),
                Expanded(
                  flex: 5,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              DonationDetailScreen(donation: item),
                        ),
                      );
                    },
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text(
                      "View Details",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E4B33),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
                if (status == 'active') const SizedBox(width: 12),
                if (status == 'active')
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFECACA), width: 1.5),
                    ),
                    child: IconButton(
                      onPressed: () => _showDeleteDialog(item),
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
                      padding: const EdgeInsets.all(14),
                      constraints: const BoxConstraints(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryIcon(String category, {Map<String, dynamic>? itemData}) {
    // Check if images array exists and has valid URLs
    final images = itemData?['images'] as List<dynamic>?;
    final imageUrl = (images != null && images.isNotEmpty)
        ? images[0]?.toString()
        : itemData?['image']?.toString();

    debugPrint(
      'MY_DONATIONS: category=$category, images=$images, imageUrl=$imageUrl',
    );

    if (imageUrl != null &&
        imageUrl.isNotEmpty &&
        imageUrl.startsWith('http')) {
      return Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: CachedNetworkImage(
          imageUrl: imageUrl,
          fit: BoxFit.cover,
          memCacheWidth: 144,
          errorWidget: (_, __, ___) => _buildFallbackIcon(category),
        ),
      );
    }

    return _buildFallbackIcon(category);
  }

  Widget _buildFallbackIcon(String category) {
    IconData icon;
    Color bgColor;

    switch (category) {
      case 'food':
        icon = Icons.restaurant_outlined;
        bgColor = const Color(0xFFFFF8E1);
        break;
      case 'appliances':
        icon = Icons.tv_outlined;
        bgColor = const Color(0xFFE3F2FD);
        break;
      case 'blood':
        icon = Icons.water_drop_outlined;
        bgColor = const Color(0xFFFFEBEE);
        break;
      case 'stationery':
        icon = Icons.menu_book_outlined;
        bgColor = const Color(0xFFF3E5F5);
        break;
      default:
        icon = Icons.inventory_2_outlined;
        bgColor = const Color(0xFFF5F5F5);
    }

    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Icon(icon, color: Colors.blue.shade700, size: 36),
    );
  }

  Widget _buildReservedByChip(Map reservedBy) {
    return Row(
      children: [
        CircleAvatar(
          radius: 10,
          backgroundImage: NetworkImage(
            reservedBy['photoUrl'] ?? 'https://via.placeholder.com/150',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            "Reserved by ${reservedBy['name'] ?? 'user'}",
            style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildRequestCountChip(int count) {
    return Row(
      children: [
        const Icon(
          Icons.people_alt_outlined,
          size: 18,
          color: Color(0xFF4CAF50),
        ),
        const SizedBox(width: 8),
        Text(
          "$count requests",
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Color(0xFF4CAF50),
          ),
        ),
      ],
    );
  }

  Widget _buildReviewButton(
    Map<String, dynamic> item, {
    required bool isReserved,
  }) {
    return Expanded(
      child: ElevatedButton(
        onPressed: () async {
          if (isReserved) {
            final result = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => CompletePickupScreen(donation: item),
              ),
            );
            if (result == true) {
              setState(() {}); // Refresh list if completed
            }
          } else {
            // TODO: Open review requests list screen
          }
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(
            0xFF0F172A,
          ), // Dark blue/black as per image
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: const Text(
          "Review Requests",
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color;
    Color textColor;
    String text = status.toUpperCase();

    switch (status) {
      case 'active':
        color = const Color(0xFFE8F5E9);
        textColor = const Color(0xFF2E7D32);
        break;
      case 'reserved':
        color = const Color(0xFFFFF3E0);
        textColor = const Color(0xFFE65100);
        break;
      case 'completed':
        color = const Color(0xFFE8F5E9);
        textColor = const Color(0xFF2E7D32);
        break;
      case 'pending':
        color = const Color(0xFFE3F2FD);
        textColor = const Color(0xFF1565C0);
        text = 'PENDING';
        break;
      default:
        color = const Color(0xFFF5F5F5);
        textColor = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: textColor.withOpacity(0.2)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: textColor,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
