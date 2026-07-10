import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:math';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../routes/app_router.dart';
import '../../services/geolocation_service.dart';
import '../../providers/app_config_provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MapViewScreen extends ConsumerStatefulWidget {
  const MapViewScreen({super.key, required this.initialPosition});

  final LatLng initialPosition;

  @override
  ConsumerState<MapViewScreen> createState() => _MapViewScreenState();
}

class _MapViewScreenState extends ConsumerState<MapViewScreen> {
  GoogleMapController? _mapController;
  final ScrollController _scrollController = ScrollController();

  Set<Marker> _markers = {};
  List<dynamic> _nearbyDonations = [];
  String? _selectedDonationId;
  String _selectedCategory = "All";
  LatLng? _currentMapCenter;

  StreamSubscription<QuerySnapshot>? _donationsSubscription;
  List<DocumentSnapshot> _latestDocs = [];
  Timer? _cameraIdleDebounce;
  LatLng? _lastProcessedCenter;

  @override
  void initState() {
    super.initState();
    _currentMapCenter = widget.initialPosition;
    _startListeningToDonations();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _donationsSubscription?.cancel();
    _cameraIdleDebounce?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MapViewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    final oldPos = oldWidget.initialPosition;
    final newPos = widget.initialPosition;

    if (oldPos != newPos) {
      _currentMapCenter = newPos;
      // Always follow the new position — no distance threshold
      _mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: newPos, zoom: 14),
        ),
      );
      if (_latestDocs.isNotEmpty) {
        _processDonations(_latestDocs);
      }
    }
  }

  void _startListeningToDonations() {
    _donationsSubscription?.cancel();

    Query query = FirebaseFirestore.instance
        .collection('donations')
        .where('status', whereIn: ['active', 'reserved']);

    if (_selectedCategory == 'All') {
      query = query.orderBy('created_at', descending: true).limit(80);
    } else {
      // Equality-only filter (no composite index needed). Deliberately no
      // orderBy('created_at') here: without a category filter, that's what
      // picks which 80 docs we get, which let high-volume categories crowd
      // out rarer ones (e.g. Blood/Appliances/Stationery) out of the window
      // entirely — selecting that chip could show partial/zero results even
      // though matching donations exist. Final display order is by distance
      // anyway (see _processDonations), so dropping orderBy here doesn't
      // change anything the user sees.
      query = query
          .where('category', isEqualTo: _selectedCategory.toLowerCase())
          .limit(80);
    }

    _donationsSubscription = query.snapshots().listen((snapshot) {
      _latestDocs = snapshot.docs;
      _processDonations(_latestDocs);
    }, onError: (e) {
      debugPrint("Map View Firestore Stream Error: $e");
    });
  }

  void _processDonations(List<DocumentSnapshot> docs) {
    final center = _currentMapCenter ?? widget.initialPosition;
    _lastProcessedCenter = center;
    final String? categoryParam = _selectedCategory == "All"
        ? null
        : _selectedCategory.toLowerCase();

    List<dynamic> items = docs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      data['id'] = doc.id;

      final location = data['location'];
      if (location != null) {
        double? itemLat;
        double? itemLng;
        if (location is GeoPoint) {
          itemLat = location.latitude;
          itemLng = location.longitude;
        } else if (location is Map) {
          itemLat = (location['_latitude'] ?? location['latitude']) as double?;
          itemLng = (location['_longitude'] ?? location['longitude']) as double?;
        }
        if (itemLat != null && itemLng != null) {
          data['distance'] = _haversineDistance(
            center.latitude,
            center.longitude,
            itemLat,
            itemLng,
          ) / 1000.0; // convert to km
          data['distance_km'] = data['distance'];
        }
      }
      return data;
    }).where((item) {
      // 1. Filter status
      final status = item['status'] ?? '';
      final allowedStatuses = ['active', 'reserved', 'pending_pickup', 'payment_authorized'];
      if (!allowedStatuses.contains(status)) return false;

      // 2. Filter category
      if (categoryParam != null) {
        if (item['category']?.toString().toLowerCase() != categoryParam) return false;
      }

      return true;
    }).toList();

    // Sort by distance
    items.sort((a, b) {
      final distA = a['distance'] ?? 999.0;
      final distB = b['distance'] ?? 999.0;
      return distA.compareTo(distB);
    });

    // Radius comes from the backend-managed config/app_settings doc.
    final radiusConfig =
        ref.read(appConfigProvider).value ?? AppRadiusConfig.fallback;
    var filteredItems = items
        .where((item) => (item['distance'] ?? 0) <= radiusConfig.donationMapRadiusKm)
        .toList();
    if (filteredItems.isEmpty) {
      filteredItems = items
          .where((item) =>
              (item['distance'] ?? 0) <= radiusConfig.donationMapFallbackRadiusKm)
          .toList();
    }

    if (filteredItems.length > 50) {
      filteredItems = filteredItems.take(50).toList();
    }

    // Filter out unapproved blood requests
    final filteredData = filteredItems.where((item) {
      if (item['category'] != 'blood') return true;
      final verificationStatus = item['verification_status'] ?? 'approved';
      return verificationStatus == 'approved';
    }).toList();

    if (mounted) {
      setState(() {
        _nearbyDonations = filteredData;
        _markers = filteredData.map((item) {
          final loc = item['location'];
          if (loc == null) return null;

          final donationId = item['donationId'] ?? item['id'] ?? UniqueKey().toString();
          final isSelected = donationId == _selectedDonationId;

          final double? lat = loc is GeoPoint
              ? loc.latitude
              : (loc is Map ? (loc['_latitude'] ?? loc['latitude'])?.toDouble() : null);
          final double? lng = loc is GeoPoint
              ? loc.longitude
              : (loc is Map ? (loc['_longitude'] ?? loc['longitude'])?.toDouble() : null);

          if (lat == null || lng == null) return null;

          return Marker(
            markerId: MarkerId(donationId),
            position: LatLng(lat, lng),
            icon: _getMarkerIcon(item['category'], isSelected: isSelected),
            infoWindow: InfoWindow(title: item['title'] ?? "Donation"),
            onTap: () => _onMarkerTapped(item),
          );
        }).whereType<Marker>().toSet();
      });
    }
  }

  void _onMarkerTapped(dynamic item) {
    final donationId = item['donationId'] ?? item['id'];
    final loc = item['location'];
    if (donationId != null) {
      setState(() => _selectedDonationId = donationId.toString());

      // Center the camera on the tapped marker
      if (loc != null && _mapController != null) {
        final double? lat = loc is GeoPoint
            ? loc.latitude
            : (loc is Map ? (loc['_latitude'] ?? loc['latitude'])?.toDouble() : null);
        final double? lng = loc is GeoPoint
            ? loc.longitude
            : (loc is Map ? (loc['_longitude'] ?? loc['longitude'])?.toDouble() : null);

        if (lat != null && lng != null) {
          _mapController!.animateCamera(
            CameraUpdate.newLatLngZoom(LatLng(lat, lng), 16),
          );
        }
      }

      // Find and scroll to the card
      final index = _nearbyDonations.indexWhere(
        (d) => (d['donationId'] ?? d['id']) == donationId,
      );
      if (index >= 0 && _scrollController.hasClients) {
        // Card width is screen width * 0.85 + 12 margin
        final cardWidth = MediaQuery.of(context).size.width * 0.85 + 12;
        final targetOffset = index * cardWidth;
        _scrollController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  /// Haversine distance between two lat/lng pairs in meters.
  double _haversineDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const R = 6371000; // earth radius in metres
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a =
        (sin(dLat / 2) * sin(dLat / 2)) +
        cos(_deg2rad(lat1)) *
            cos(_deg2rad(lat2)) *
            (sin(dLon / 2) * sin(dLon / 2));
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }

  double _deg2rad(double deg) => deg * (pi / 180);

  BitmapDescriptor _getMarkerIcon(String? category, {bool isSelected = false}) {
    if (isSelected) {
      // Return a larger/different marker for selected item
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
    }
    switch (category?.toLowerCase()) {
      case 'food':
        return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
      case 'blood':
        return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
      default:
        return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
    }
  }

  void _onCardTapped(dynamic item) {
    debugPrint('Card tapped: ${item['title']}');
    final loc = item['location'];
    final donationId = item['donationId'] ?? item['id'];

    if (loc == null) {
      debugPrint('Location is null for item: ${item['title']}');
      return;
    }

    if (_mapController == null) {
      debugPrint('Map controller is null');
      return;
    }

    try {
      final double? lat = loc is GeoPoint
          ? loc.latitude
          : (loc is Map ? (loc['_latitude'] ?? loc['latitude'])?.toDouble() : null);
      final double? lng = loc is GeoPoint
          ? loc.longitude
          : (loc is Map ? (loc['_longitude'] ?? loc['longitude'])?.toDouble() : null);

      if (lat == null || lng == null) {
        debugPrint('Latitude or longitude is null: lat=$lat, lng=$lng');
        return;
      }

      final position = LatLng(lat, lng);
      debugPrint('Moving camera to: $position');

      setState(() {
        _selectedDonationId = donationId?.toString();
      });

      // Animate camera to the donation location
      _mapController!.animateCamera(CameraUpdate.newLatLngZoom(position, 16));

      // Refresh markers to show selected state
      if (_latestDocs.isNotEmpty) {
        _processDonations(_latestDocs);
      }

      // Show marker InfoWindow on card tap after a brief delay
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (donationId != null && _mapController != null) {
          _mapController!.showMarkerInfoWindow(MarkerId(donationId.toString()));
        }
      });
    } catch (e) {
      debugPrint('Error in _onCardTapped: $e');
    }
  }

  void _onViewDetailsPressed(dynamic item) {
    debugPrint('View Details button pressed for: ${item['title']}');
    if (context.mounted) {
      context.goToDonationDetail(item);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Re-filter markers if the backend changes the radius config live.
    ref.listen(appConfigProvider, (_, __) {
      if (_latestDocs.isNotEmpty) {
        _processDonations(_latestDocs);
      }
    });

    return Scaffold(
      body: Stack(
        children: [
          // 1. Google Map Layer
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: widget.initialPosition,
              zoom: 14,
            ),
            onMapCreated: (controller) {
              _mapController = controller;
              // Animate to the actual position once the controller is ready
              // (initialCameraPosition may be the default fallback)
              controller.animateCamera(
                CameraUpdate.newLatLngZoom(widget.initialPosition, 14),
              );
            },
            onCameraMove: (position) {
              _currentMapCenter = position.target;
            },
            onCameraIdle: () {
              // Debounce: only reprocess if camera stays idle for 400ms
              _cameraIdleDebounce?.cancel();
              _cameraIdleDebounce = Timer(const Duration(milliseconds: 400), () {
                if (!mounted || _latestDocs.isEmpty) return;
                final center = _currentMapCenter;
                // Skip recompute if the camera barely moved since the last pass —
                // avoids re-sorting/re-filtering on every minor pan/zoom jitter.
                if (center != null &&
                    _lastProcessedCenter != null &&
                    _haversineDistance(
                          center.latitude,
                          center.longitude,
                          _lastProcessedCenter!.latitude,
                          _lastProcessedCenter!.longitude,
                        ) <
                        300) {
                  return;
                }
                _processDonations(_latestDocs);
              });
            },
            markers: _markers,
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
          ),

          // 2. Custom UI Overlay (Category Row)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: _buildCategoryRow(),
            ),
          ),

          // 3. Bottom Carousel (Fixed Height & Error Handling)
          Positioned(
            bottom: 40, // Adjusted to sit above the bottom nav bar
            left: 0,
            right: 0,
            child: _nearbyDonations.isEmpty
                ? const SizedBox.shrink()
                : SizedBox(
                    height: 160, // Taller container for premium card layout
                    child: ListView.builder(
                      controller: _scrollController,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _nearbyDonations.length,
                      itemBuilder: (context, index) =>
                          _buildBottomListCard(_nearbyDonations[index]),
                    ),
                  ),
          ),

          // 4. Recenter FAB
          Positioned(
            right: 16,
            bottom: 260, // Lifted up so it doesn't overlap the carousel
            child: FloatingActionButton(
              mini: true,
              backgroundColor: Colors.white,
              onPressed: () async {
                final pos = await GeolocationService.getCurrentPosition();
                if (pos != null && mounted) {
                  final currentLatLng = LatLng(pos.latitude, pos.longitude);
                  await _mapController?.animateCamera(
                    CameraUpdate.newLatLngZoom(currentLatLng, 14),
                  );
                } else {
                  await _mapController?.animateCamera(
                    CameraUpdate.newLatLngZoom(widget.initialPosition, 14),
                  );
                }
              },
              child: const Icon(Icons.my_location, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryRow() {
    final cats = ["All", "Blood", "Food", "Appliances", "Stationery"];
    return SizedBox(
      height: 40,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: cats.length,
        itemBuilder: (context, i) {
          bool sel = _selectedCategory == cats[i];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(cats[i]),
              selected: sel,
              onSelected: (v) {
                if (v) {
                  setState(() => _selectedCategory = cats[i]);
                  // Re-subscribe with the new category filter applied
                  // server-side, rather than re-filtering the old
                  // recency-capped batch client-side.
                  _startListeningToDonations();
                }
              },
              selectedColor: Colors.green,
              labelStyle: TextStyle(color: sel ? Colors.white : Colors.black87),
              backgroundColor: Colors.white,
              shape: StadiumBorder(
                side: BorderSide(color: Colors.grey.shade200),
              ),
            ),
          );
        },
      ),
    );
  }

  String _getTimeAgo(dynamic createdAt) {
    if (createdAt == null) return "recent";
    DateTime? dt;
    if (createdAt is Timestamp) {
      dt = createdAt.toDate();
    } else if (createdAt is Map) {
      final seconds = createdAt['_seconds'] ?? createdAt['seconds'];
      if (seconds != null) {
        dt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
      }
    } else if (createdAt is String) {
      dt = DateTime.tryParse(createdAt);
    } else if (createdAt is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(createdAt);
    }

    if (dt == null) return "recent";
    final diff = DateTime.now().difference(dt);
    if (diff.inDays > 0) {
      return "${diff.inDays}d ago";
    } else if (diff.inHours > 0) {
      return "${diff.inHours}h ago";
    } else if (diff.inMinutes > 0) {
      return "${diff.inMinutes}m ago";
    } else {
      return "just now";
    }
  }

  Widget _buildBottomListCard(dynamic item) {
    // Determine the image URL or use a local backup asset to avoid 403 errors
    final List images = item['images'] as List? ?? [];
    final String imageUrl = images.isNotEmpty ? images[0] : "";
    final donationId = item['donationId'] ?? item['id'];
    final isSelected = donationId?.toString() == _selectedDonationId;

    final String? statusRaw = item['status']?.toString().toLowerCase();
    final bool isReserved = statusRaw == 'reserved' ||
        statusRaw == 'pending_pickup' ||
        statusRaw == 'payment_authorized';

    // Format distance nicely
    String distanceStr = "Nearby";
    if (item['distance'] != null) {
      final d = item['distance'];
      if (d is num) {
        distanceStr = d < 1
            ? "${(d * 1000).toInt()}m"
            : "${d.toStringAsFixed(1)}km";
      } else if (d is String) {
        final distNum = double.tryParse(d) ?? 0;
        distanceStr = distNum < 1
            ? "${(distNum * 1000).toInt()}m"
            : "${distNum.toStringAsFixed(1)}km";
      }
    }

    final timeAgoStr = _getTimeAgo(item['created_at'] ?? item['createdAt']);

    return InkWell(
      onTap: () => _onCardTapped(item),
      borderRadius: BorderRadius.circular(24),
      child: Opacity(
        opacity: isReserved ? 0.72 : 1.0,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.85,
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFF1F8E9)
                : (isReserved ? const Color(0xFFF5F5F5) : Colors.white),
            borderRadius: BorderRadius.circular(24),
            border: isSelected
                ? Border.all(color: const Color(0xFF4CAF50), width: 2)
                : (isReserved ? Border.all(color: Colors.grey.shade300, width: 1) : null),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isReserved ? 0.03 : 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              // Fixed size image container with error handling
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 100,
                  height: 100,
                  color: Colors.grey.shade100,
                  child: (imageUrl.isNotEmpty &&
                          imageUrl.startsWith('http') &&
                          !imageUrl.contains('example.com') &&
                          !imageUrl.contains('placeholder'))
                      ? CachedNetworkImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          memCacheWidth: 200,
                          placeholder: (context, url) =>
                              _buildCardPlaceholder(item['category']),
                          errorWidget: (context, error, stackTrace) =>
                              _buildCardPlaceholder(item['category']),
                        )
                      : _buildCardPlaceholder(item['category']),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "${item['category'].toString().toUpperCase()} • VERIFIED",
                          style: TextStyle(
                            color: Colors.green.shade700,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isReserved ? Colors.orange.shade50 : const Color(0xFFE8F5E9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isReserved ? "Reserved" : "Free",
                            style: TextStyle(
                              color: isReserved ? Colors.orange.shade800 : Colors.green,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item['title'] ?? "No Title",
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.near_me, size: 13, color: Colors.grey.shade600),
                        const SizedBox(width: 4),
                        Text(
                          "$distanceStr • $timeAgoStr",
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                        ),
                      ],
                    ),
                    const Spacer(),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        debugPrint('View Details button tapped');
                        _onViewDetailsPressed(item);
                      },
                      child: Container(
                        width: double.infinity,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F5E9),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Center(
                          child: Text(
                            "VIEW DETAILS",
                            style: TextStyle(
                              color: Colors.green,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardPlaceholder(String? category) {
    final cat = category?.toLowerCase() ?? "";
    IconData iconData;
    switch (cat) {
      case 'food':
        iconData = Icons.restaurant;
        break;
      case 'blood':
        iconData = Icons.bloodtype;
        break;
      case 'appliances':
        iconData = Icons.inventory_2;
        break;
      case 'stationery':
        iconData = Icons.menu_book;
        break;
      default:
        iconData = Icons.inventory_2;
    }
    return Center(
      child: Icon(
        iconData,
        color: Colors.grey.shade400,
        size: 36,
      ),
    );
  }
}
