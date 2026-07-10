// lib/providers/donations_provider.dart
// Riverpod providers for real-time donation data using Firestore streams
// Replaces cached API calls with live Firestore listeners

import 'dart:math' show sin, cos, sqrt, atan2;
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:givelocally_app/services/api_service.dart';

/// Provider for Firestore instance
final firestoreProvider = Provider<FirebaseFirestore>((ref) {
  return FirebaseFirestore.instance;
});

/// Provider for real-time blood requests stream
/// Uses Firestore .snapshots() for real-time updates
/// Filters for approved blood requests only (visible to donors)
final bloodRequestsStreamProvider =
    StreamProvider.family<QuerySnapshot, ({double lat, double lng})>((
      ref,
      coords,
    ) {
      final firestore = ref.read(firestoreProvider);

      return firestore
          .collection('donations')
          .where('category', isEqualTo: 'blood')
          .where('status', isEqualTo: 'active')
          .where('verification_status', isEqualTo: 'approved')
          .orderBy('created_at', descending: true)
          .limit(10)
          .snapshots();
    });

/// Provider for real-time food donations stream
final foodDonationsStreamProvider =
    StreamProvider.family<QuerySnapshot, ({double lat, double lng})>((
      ref,
      coords,
    ) {
      final firestore = ref.read(firestoreProvider);

      return firestore
          .collection('donations')
          .where('category', isEqualTo: 'food')
          .where('status', isEqualTo: 'active')
          .orderBy('created_at', descending: true)
          .limit(5)
          .snapshots();
    });

/// Provider for real-time other items stream (appliances + stationery)
final otherItemsStreamProvider =
    StreamProvider.family<QuerySnapshot, ({double lat, double lng})>((
      ref,
      coords,
    ) {
      final firestore = ref.read(firestoreProvider);

      return firestore
          .collection('donations')
          .where('category', whereIn: ['appliances', 'stationery', 'clothes', 'toys_games'])
          .where('status', isEqualTo: 'active')
          .orderBy('created_at', descending: true)
          .limit(5)
          .snapshots();
    });

/// Provider for all nearby donations (for search results)
final nearbyDonationsStreamProvider =
    StreamProvider.family<
      QuerySnapshot,
      ({double lat, double lng, String? category, double radiusKm})
    >((ref, params) {
      final firestore = ref.read(firestoreProvider);

      Query query = firestore
          .collection('donations')
          .where('status', isEqualTo: 'active')
          .orderBy('created_at', descending: true);

      if (params.category != null && params.category!.isNotEmpty) {
        query = query.where('category', isEqualTo: params.category);
      }

      return query.limit(50).snapshots();
    });

/// Provider to invalidate cache and trigger refresh
/// Call this when a new donation is created
class DonationRefreshNotifier extends StateNotifier<DateTime> {
  DonationRefreshNotifier() : super(DateTime.now());

  void refresh() {
    state = DateTime.now();
  }
}

/// Provider for donation refresh trigger
final donationRefreshProvider =
    StateNotifierProvider<DonationRefreshNotifier, DateTime>((ref) {
      return DonationRefreshNotifier();
    });

/// Combined provider that listens to refresh trigger and returns stream
/// This allows manual refresh while maintaining real-time updates
/// Filters for approved blood requests only
final refreshableBloodRequestsProvider =
    StreamProvider.family<
      List<Map<String, dynamic>>,
      ({double lat, double lng})
    >((ref, coords) {
      ref.watch(donationRefreshProvider);

      final firestore = ref.read(firestoreProvider);

      return firestore
          .collection('donations')
          .where('category', isEqualTo: 'blood')
          .where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized'])
          .where('verification_status', isEqualTo: 'approved')
          .orderBy('created_at', descending: true)
          .limit(15)
          .snapshots()
          .map((snapshot) {
            final list = snapshot.toDonationListWithDistance(coords.lat, coords.lng);
            return list.take(10).toList();
          });
    });

/// Provider for pending blood requests (admin use only)
/// No location-based filtering needed for admin review
final adminPendingBloodRequestsProvider = StreamProvider<QuerySnapshot>((ref) {
  final firestore = ref.read(firestoreProvider);
  return firestore
      .collection('donations')
      .where('category', isEqualTo: 'blood')
      .where('verification_status', isEqualTo: 'pending')
      .orderBy('created_at', descending: true)
      .limit(20)
      .snapshots()
      .handleError((e) {
        if (e is FirebaseException && e.toString().contains('requires an index')) {
          debugPrint('***************************************************');
          debugPrint('🔗 CLOUD FIRESTORE INDEX REQUIRED 🔗');
          debugPrint('A query in DonationsProvider (Admin Pending) requires a composite index.');
          debugPrint('Click this link in your logs above:');
          debugPrint('${e.code}: ${e.message}');
          debugPrint('***************************************************');
        }
        throw e;
      });
});

final refreshableFoodDonationsProvider =
    StreamProvider.family<
      List<Map<String, dynamic>>,
      ({double lat, double lng})
    >((ref, coords) {
      ref.watch(donationRefreshProvider);
      final firestore = ref.read(firestoreProvider);

      return firestore
          .collection('donations')
          .where('category', isEqualTo: 'food')
          .where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized'])
          .orderBy('created_at', descending: true)
          .limit(5)
          .snapshots()
          .map((snapshot) =>
              snapshot.toDonationListWithDistance(coords.lat, coords.lng));
    });

final refreshableOtherItemsProvider =
    StreamProvider.family<
      List<Map<String, dynamic>>,
      ({double lat, double lng})
    >((ref, coords) {
      ref.watch(donationRefreshProvider);
      final firestore = ref.read(firestoreProvider);

      return firestore
          .collection('donations')
          .where('category', whereIn: ['appliances', 'stationery', 'clothes', 'toys_games'])
          .where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized'])
          .orderBy('created_at', descending: true)
          .limit(5)
          .snapshots()
          .map((snapshot) =>
              snapshot.toDonationListWithDistance(coords.lat, coords.lng));
    });

final refreshableAppliancesProvider =
    StreamProvider.family<List<Map<String, dynamic>>, ({double lat, double lng})>(
      (ref, coords) {
        ref.watch(donationRefreshProvider);
        return ref.read(firestoreProvider)
            .collection('donations')
            .where('category', isEqualTo: 'appliances')
            .where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized'])
            .orderBy('created_at', descending: true)
            .limit(5)
            .snapshots()
            .map((s) => s.toDonationListWithDistance(coords.lat, coords.lng));
      },
    );

final refreshableStationeryProvider =
    StreamProvider.family<List<Map<String, dynamic>>, ({double lat, double lng})>(
      (ref, coords) {
        ref.watch(donationRefreshProvider);
        return ref.read(firestoreProvider)
            .collection('donations')
            .where('category', isEqualTo: 'stationery')
            .where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized'])
            .orderBy('created_at', descending: true)
            .limit(5)
            .snapshots()
            .map((s) => s.toDonationListWithDistance(coords.lat, coords.lng));
      },
    );

final refreshableClothesProvider =
    StreamProvider.family<List<Map<String, dynamic>>, ({double lat, double lng})>(
      (ref, coords) {
        ref.watch(donationRefreshProvider);
        return ref.read(firestoreProvider)
            .collection('donations')
            .where('category', isEqualTo: 'clothes')
            .where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized'])
            .orderBy('created_at', descending: true)
            .limit(5)
            .snapshots()
            .map((s) => s.toDonationListWithDistance(coords.lat, coords.lng));
      },
    );

final refreshableToysProvider =
    StreamProvider.family<List<Map<String, dynamic>>, ({double lat, double lng})>(
      (ref, coords) {
        ref.watch(donationRefreshProvider);
        return ref.read(firestoreProvider)
            .collection('donations')
            .where('category', isEqualTo: 'toys_games')
            .where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized'])
            .orderBy('created_at', descending: true)
            .limit(5)
            .snapshots()
            .map((s) => s.toDonationListWithDistance(coords.lat, coords.lng));
      },
    );

/// Helper to extract DateTime from multiple date field formats robustly
DateTime _extractDateTime(Map<String, dynamic> item) {
  final dateData =
      item['createdAt'] ??
      item['created_at'] ??
      item['timestamp'] ??
      (item['pickup_window'] != null
          ? item['pickup_window']['start_date']
          : null);

  if (dateData == null) return DateTime(2000);

  if (dateData is Timestamp) {
    return dateData.toDate();
  }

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

/// Real-time stream for "View All" screen — covers single category, multi-category,
/// and the catch-all (empty category = all donations).
final viewAllDonationsStreamProvider = StreamProvider.family<
  List<Map<String, dynamic>>,
  ({double lat, double lng, String category, List<String>? categories, int limit})
>((ref, params) {
  ref.watch(donationRefreshProvider);
  final firestore = ref.read(firestoreProvider);

  Query query = firestore
      .collection('donations')
      .where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized'])
      .orderBy('created_at', descending: true)
      .limit(params.limit);

  if (params.categories != null && params.categories!.isNotEmpty) {
    query = query.where('category', whereIn: params.categories);
  } else if (params.category.isNotEmpty) {
    query = query.where('category', isEqualTo: params.category);
  }

  return query
      .snapshots()
      .map((snapshot) => snapshot.toDonationListWithDistance(params.lat, params.lng));
});

/// Provider for item requests using Cloud Function API
final refreshableItemRequestsProvider =
    FutureProvider.family<
      List<Map<String, dynamic>>,
      ({double lat, double lng})
    >((ref, coords) async {
      ref.watch(donationRefreshProvider);

      debugPrint("GIVELOCALLY_DEBUG: refreshableItemRequestsProvider coordinates = lat:${coords.lat}, lng:${coords.lng}");
      final apiService = ApiService();
      try {
        final res = await apiService.getItemRequests(
          latitude: coords.lat,
          longitude: coords.lng,
        );
        debugPrint("GIVELOCALLY_DEBUG: ApiService.getItemRequests keys = ${res.keys}");
        final List<dynamic> list = res['requests'] as List<dynamic>? ?? [];
        debugPrint("GIVELOCALLY_DEBUG: Fetched ${list.length} item requests");
        if (list.isNotEmpty) {
          debugPrint("GIVELOCALLY_DEBUG: First request data = ${list.first}");
        }

        // Map elements, extract distance if needed and cast type
        final items = list.map((item) {
          final map = Map<String, dynamic>.from(item);
          if (map['id'] == null) {
            map['id'] = map['requestId']?.toString();
          }
          return map;
        }).toList();

        // Sort by creation date descending in memory
        items.sort((a, b) {
          final dateA = _extractDateTime(a);
          final dateB = _extractDateTime(b);
          return dateB.compareTo(dateA);
        });

        debugPrint("GIVELOCALLY_DEBUG: Returning ${items.take(5).length} requests for home list feed");
        return items.take(5).toList();
      } catch (e, stack) {
        debugPrint("GIVELOCALLY_DEBUG: Error in refreshableItemRequestsProvider: $e\n$stack");
        rethrow;
      }
    });

/// Extension to convert QuerySnapshot to List<Map<String, dynamic>>
extension QuerySnapshotExtension on QuerySnapshot {
  List<Map<String, dynamic>> toDonationList() {
    return docs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      data['id'] = doc.id;
      return data;
    }).toList();
  }

  /// Convert QuerySnapshot to List<Map<String, dynamic>> with distance calculation
  List<Map<String, dynamic>> toDonationListWithDistance(
    double userLat,
    double userLng,
  ) {
    return docs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      data['id'] = doc.id;

      // Calculate distance if location is available
      final location = data['location'];
      if (location != null) {
        double? lat;
        double? lng;

        // Handle GeoPoint from Firestore SDK
        if (location is GeoPoint) {
          lat = location.latitude;
          lng = location.longitude;
        }
        // Handle map format from API
        else if (location is Map) {
          lat = (location['_latitude'] ?? location['latitude']) as double?;
          lng = (location['_longitude'] ?? location['longitude']) as double?;
        }

        if (lat != null && lng != null) {
          data['distance'] = _calculateDistance(userLat, userLng, lat, lng);
        }
      }

      return data;
    }).toList();
  }
}

/// Calculate Haversine distance in km between two coordinates
double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
  const R = 6371; // earth radius in km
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

double _deg2rad(double deg) => deg * (3.14159265358979323846 / 180);

// ─────────────────────────────────────────────
// Platform-wide stats for the home stats banner
// ─────────────────────────────────────────────

class PlatformStats {
  final int totalDonations;
  final int bloodRequests;
  final int itemsReceived;

  const PlatformStats({
    this.totalDonations = 0,
    this.bloodRequests = 0,
    this.itemsReceived = 0,
  });
}

/// Personal stats for the signed-in user, shown in the home stats banner:
/// donations they've posted, blood requests they've posted, and items
/// they've received (picked up) from other donors. Watches
/// [donationRefreshProvider] so it recomputes after creating a donation or
/// completing a pickup, instead of staying cached for the whole session.
final platformStatsProvider = FutureProvider<PlatformStats>((ref) async {
  ref.watch(donationRefreshProvider);

  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return const PlatformStats();

  final db = FirebaseFirestore.instance;
  try {
    // Simple single-field-equality queries only — no composite index needed.
    final results = await Future.wait([
      db.collection('donations').where('donorId', isEqualTo: uid).count().get(),
      db
          .collection('donations')
          .where('donorId', isEqualTo: uid)
          .where('category', isEqualTo: 'blood')
          .count()
          .get(),
      db
          .collection('donations')
          .where('claimed_by', isEqualTo: uid)
          .where('status', isEqualTo: 'completed')
          .count()
          .get(),
    ]);
    final myDonationsCount = results[0].count ?? 0;
    final myBloodCount = results[1].count ?? 0;
    return PlatformStats(
      totalDonations: myDonationsCount - myBloodCount, // non-blood donations
      bloodRequests: myBloodCount,
      itemsReceived: results[2].count ?? 0,
    );
  } catch (_) {
    return const PlatformStats();
  }
});
