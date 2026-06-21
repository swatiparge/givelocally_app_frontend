// lib/screens/home/view_all_items_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../widgets/ListView/urgent_blood_request_card.dart';
import '../../routes/app_router.dart';
import '../../config/default_location.dart';

class ViewAllItemsScreen extends ConsumerStatefulWidget {
  const ViewAllItemsScreen({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _ViewAllItemsScreenState();
}

class _ViewAllItemsScreenState extends ConsumerState<ViewAllItemsScreen> {
  late Future<List<dynamic>> _fetchFuture;
  final ApiService _apiService = ApiService();
  double? _currentRadius; // default to show everything initially

  @override
  void initState() {
    super.initState();
    _initFetch();
  }

  void _initFetch() {
    // Categories to fetch. Adjust as needed.
    final categories = ["food", "appliances", "stationery", "blood"]; // add more if required
    // Get user coordinates from userModelProvider, fallback to defaults
    final userModelAsync = ref.read(userModelProvider);
    final user = userModelAsync.value;
    double lat = user?.latitude ?? kDefaultLat;
    double lng = user?.longitude ?? kDefaultLng;
    final isWithinIndia = lat >= 8.0 && lat <= 37.0 && lng >= 68.0 && lng <= 97.0;
    if (!isWithinIndia) {
      lat = kDefaultLat;
      lng = kDefaultLng;
    }

    // Fetch donations for all categories.
    final donationsFuture = _apiService.fetchMultipleCategories(
      lat: lat,
      lng: lng,
      categories: categories,
      radiusKm: _currentRadius ?? 10000.0,
      limit: 50,
    );

    // Fetch item requests (e.g., food, appliances, stationery requests).
    final requestsFuture = _apiService.getItemRequests(
      latitude: lat,
      longitude: lng,
    ).then((res) => (res['requests'] as List<dynamic>? ?? []));

    // Merge both lists once both futures complete.
    _fetchFuture = Future.wait([donationsFuture, requestsFuture]).then((lists) {
      final all = <dynamic>[];
      all.addAll(lists[0] as List<dynamic>);
      all.addAll(lists[1] as List<dynamic>);
      return all;
    });
  }

  List<dynamic> _applySorting(List<dynamic> items) {
    final sorted = List<dynamic>.from(items);
    sorted.sort((a, b) {
      final aDate = _extractDateTime(a);
      final bDate = _extractDateTime(b);
      return bDate.compareTo(aDate);
    });
    return sorted;
  }

  DateTime _extractDateTime(dynamic item) {
    final dateData = item['createdAt'] ??
        item['created_at'] ??
        item['timestamp'] ??
        (item['pickup_window'] != null ? item['pickup_window']['start_date'] : null) ??
        item['expiry_date'];
    if (dateData == null) return DateTime(2000);
    if (dateData is Map) {
      final secs = dateData['_seconds'] ?? dateData['seconds'] ?? 0;
      return DateTime.fromMillisecondsSinceEpoch(secs * 1000);
    }
    if (dateData is int) {
      return DateTime.fromMillisecondsSinceEpoch(dateData < 10000000000 ? dateData * 1000 : dateData);
    }
    if (dateData is String) return DateTime.tryParse(dateData) ?? DateTime(2000);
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
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.black), onPressed: () => Navigator.pop(context)),
        title: const Text('All Items', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(() {
            _initFetch();
          });
          await _fetchFuture;
        },
        child: Column(
          children: [
            _buildFilterBar(),
            Expanded(
              child: FutureBuilder<List<dynamic>>(
                future: _fetchFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }
                  final items = _applySorting(snapshot.data ?? []);
                  if (items.isEmpty) {
                    return const Center(child: Text('No items found.'));
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final isRequest = item['isRequest'] == true || item['category'] == 'requests';
                      if (isRequest) {
                        return _buildRequestCard(context, item);
                      }
                      if (item['category'] == 'blood') {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: InkWell(
                            onTap: () => context.goToDonationDetail(item as Map<String, dynamic>),
                            borderRadius: BorderRadius.circular(16),
                            child: UrgentBloodRequestCard(donation: item, isPostedByMe: false),
                          ),
                        );
                      }
                      return _buildVerticalListCard(context, item, false);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 2, offset: const Offset(0, 2))],
      ),
      child: Row(
        children: [
          const Icon(Icons.tune, size: 18, color: Colors.green),
          const SizedBox(width: 8),
          const Text('Distance Filter:', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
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
      decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.green.shade200)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<double?>(
          value: _currentRadius,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down, color: Colors.green.shade700),
          style: TextStyle(color: Colors.green.shade900, fontWeight: FontWeight.bold, fontSize: 13),
          items: [
            const DropdownMenuItem<double?>(value: null, child: Text('All')),
            ...[1.0, 3.0, 5.0, 10.0, 50.0].map((radius) => DropdownMenuItem<double?>(value: radius, child: Text('${radius.toInt()} km'))),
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

  Widget _buildVerticalListCard(BuildContext context, dynamic item, bool isPostedByMe) {
    // Placeholder implementation – you can reuse the existing card from view_all_donations_screen.dart for richer UI.
    return ListTile(
      title: Text(item['title'] ?? 'Item'),
      subtitle: Text(item['category'] ?? 'Category'),
      trailing: isPostedByMe ? const Icon(Icons.person) : null,
    );
  }

  Widget _buildRequestCard(BuildContext context, dynamic item) {
    // Simple placeholder for request items.
    return ListTile(
      leading: const Icon(Icons.request_page),
      title: Text(item['item_name'] ?? 'Request'),
      subtitle: Text(item['category'] ?? 'Request'),
    );
  }
}
