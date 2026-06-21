import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math' show sin, cos, sqrt, atan2;

const bool _kDebugLogging = false;

void _log(String message) {
  if (_kDebugLogging && kDebugMode) {
    debugPrint(message);
  }
}

class _PendingRequest {
  final Completer<List<dynamic>> completer;
  final double? lat;
  final double? lng;
  final String? category;
  final String? searchQuery;
  final double? radiusKm;
  final int? limit;
  final String? idToken;

  _PendingRequest({
    required this.completer,
    this.lat,
    this.lng,
    this.category,
    this.searchQuery,
    this.radiusKm,
    this.limit,
    this.idToken,
  });
}

class ApiService {
  // Singleton Pattern
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  FirebaseFunctions get _functions => FirebaseFunctions.instanceFor(
        region: 'asia-southeast1',
      );

  final String _nearbyDonationsUrl =
      "https://getnearbydonations-u6nq5a5ajq-as.a.run.app";
  final String _receivedItemsUrl =
      "https://getreceiveditems-u6nq5a5ajq-as.a.run.app";
  final String _searchDonationsUrl =
      "https://searchdonations-u6nq5a5ajq-as.a.run.app";
  final String _notificationsUrl =
      "https://getnotifications-u6nq5a5ajq-as.a.run.app";
  final String _getUserChatsUrl =
      "https://getuserchats-u6nq5a5ajq-as.a.run.app";
  final String _getChatMessagesUrl =
      "https://getchatmessages-u6nq5a5ajq-as.a.run.app";
  final String _sendMessageUrl = "https://sendmessage-u6nq5a5ajq-as.a.run.app";
  
  // Forum URLs
  final String _getForumPostsUrl = "https://getforumposts-u6nq5a5ajq-as.a.run.app";
  final String _createForumPostUrl = "https://createforumpost-u6nq5a5ajq-as.a.run.app";
  final String _getForumPostByIdUrl = "https://getforumpostbyid-u6nq5a5ajq-as.a.run.app";
  final String _getForumCommentsUrl = "https://getforumcomments-u6nq5a5ajq-as.a.run.app";
  final String _createForumCommentUrl = "https://createforumcomment-u6nq5a5ajq-as.a.run.app";
  final String _toggleForumLikeUrl = "https://toggleforumlike-u6nq5a5ajq-as.a.run.app";
  final String _toggleCommentLikeUrl = "https://togglecommentlike-u6nq5a5ajq-as.a.run.app";
  final String _updateForumPostUrl = "https://updateforumpost-u6nq5a5ajq-as.a.run.app";
  final String _deleteForumPostUrl = "https://deleteforumpost-u6nq5a5ajq-as.a.run.app";

  // Event URLs
  final String _getEventsUrl = "https://getevents-u6nq5a5ajq-as.a.run.app";
  final String _getEventByIdUrl = "https://geteventbyid-u6nq5a5ajq-as.a.run.app";
  final String _createEventUrl = "https://createevent-u6nq5a5ajq-as.a.run.app";
  final String _updateEventUrl = "https://updateevent-u6nq5a5ajq-as.a.run.app";
  final String _cancelEventUrl = "https://cancelevent-u6nq5a5ajq-as.a.run.app";

  // Item Request URLs
  final String _createItemRequestUrl = "https://createitemrequest-u6nq5a5ajq-as.a.run.app";
  final String _getItemRequestsUrl = "https://getitemrequests-u6nq5a5ajq-as.a.run.app";
  final String _getItemRequestByIdUrl = "https://getitemrequestbyid-u6nq5a5ajq-as.a.run.app";
  final String _getMyItemRequestsUrl = "https://getmyitemrequests-u6nq5a5ajq-as.a.run.app";
  final String _cancelItemRequestUrl = "https://cancelitemrequest-u6nq5a5ajq-as.a.run.app";

  // Cache and Request Deduplication
  final Map<String, DateTime> _lastRequestTime = {};
  final Map<String, List<dynamic>> _dataCache = {};
  final Map<String, Future<List<dynamic>>> _inflightRequests = {};

  /// Clears all cached data. Call this when new donations are created.
  void clearCache() {
    _dataCache.clear();
    _lastRequestTime.clear();
    _inflightRequests.clear();
    _debounceTimer?.cancel();
    _pendingRequests.clear();
    debugPrint("API_SERVICE: Cache cleared");
  }

  /// Clears cache for nearby donations only
  void clearNearbyDonationsCache() {
    _dataCache.removeWhere((key, _) => key.startsWith('nearby_'));
    _lastRequestTime.removeWhere((key, _) => key.startsWith('nearby_'));
    debugPrint("API_SERVICE: Nearby donations cache cleared");
  }

  /// Clears received items cache so next fetch returns fresh data.
  /// Call after a successful reservation payment.
  void clearReceivedItemsCache() {
    _dataCache.remove('pending');
    _dataCache.remove('completed');
    _lastRequestTime.remove('pending');
    _lastRequestTime.remove('completed');
    debugPrint("API_SERVICE: Received items cache cleared");
  }

  // Debouncing - single timer for all requests
  Timer? _debounceTimer;
  final Map<String, _PendingRequest> _pendingRequests = {};

  static const Duration _debounceDelay = Duration(milliseconds: 500);
  static const int _cachePrecision = 2; // ~1.1km precision
  static const int _cacheTtlMinutes = 10;

  /// Helper to get App Check token for raw HTTP requests
  Future<String?> _getAppCheckToken() async {
    try {
      // Use forceRefresh: false to get cached token when possible (improves latency)
      final result = await FirebaseAppCheck.instance.getToken(false);
      return result;
    } catch (e) {
      debugPrint("API_SERVICE: Failed to get App Check token: $e");
      return null;
    }
  }

  /// Universal helper for calling Cloud Functions via raw HTTP (HTTPS/Port 443)
  /// This is more resilient to gRPC-specific network throttling.
  Future<dynamic> _callRawHttpFunction({
    required String url,
    required Map<String, dynamic> data,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("User not authenticated");

      // Use false to get cached token when possible (improves latency)
      final idToken = await user.getIdToken(false);
      final appCheckToken = await _getAppCheckToken();

      final response = await http.post(
        Uri.parse(url),
        headers: {
          "Content-Type": "application/json",
          "X-Firebase-AppCheck": appCheckToken ?? "",
          "Authorization": "Bearer $idToken",
        },
        body: jsonEncode({"data": data}),
      ).timeout(timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded['result'];
      } else {
        throw Exception("Server Error: ${response.statusCode} - ${response.body}");
      }
    } catch (e) {
      debugPrint("API_SERVICE: RAW_HTTP_ERROR for $url: $e");
      rethrow;
    }
  }

  Future<List<dynamic>> fetchNearbyDonations({
    required double lat,
    required double lng,
    String? category,
    required double radiusKm,
    int limit = 10,
    bool forceRefresh = false,
  }) async {
    final cacheKey =
        "nearby_${category ?? 'all'}_${lat.toStringAsFixed(_cachePrecision)}_${lng.toStringAsFixed(_cachePrecision)}_r${radiusKm.toInt()}_l$limit";
    final now = DateTime.now();

    if (!forceRefresh &&
        _lastRequestTime.containsKey(cacheKey) &&
        now.difference(_lastRequestTime[cacheKey]!).inMinutes <
            _cacheTtlMinutes &&
        _dataCache.containsKey(cacheKey)) {
      return List.from(_dataCache[cacheKey]!);
    }

    if (_inflightRequests.containsKey(cacheKey)) {
      return _inflightRequests[cacheKey]!;
    }

    return _debouncedFetch(
      cacheKey: cacheKey,
      lat: lat,
      lng: lng,
      category: category,
      radiusKm: radiusKm,
      limit: limit,
    );
  }

  Future<List<dynamic>> searchDonations({
    String? searchQuery,
    double? lat,
    double? lng,
    int limit = 20,
  }) async {
    final query = (searchQuery ?? "").trim();
    final cacheKey = "search_fuzzy_${query.toLowerCase()}_l$limit";
    final now = DateTime.now();

    if (_lastRequestTime.containsKey(cacheKey) &&
        now.difference(_lastRequestTime[cacheKey]!).inMinutes < 2 &&
        _dataCache.containsKey(cacheKey)) {
      debugPrint(
        "API_SERVICE: Returning cached fuzzy search results for $cacheKey",
      );
      return List.from(_dataCache[cacheKey]!);
    }

    return _debouncedFetch(
      cacheKey: cacheKey,
      searchQuery: query,
      lat: lat,
      lng: lng,
      radiusKm: 0, // Not used for search
      limit: limit,
    );
  }

  Future<List<dynamic>> _debouncedFetch({
    required String cacheKey,
    double? lat,
    double? lng,
    String? category,
    String? searchQuery,
    double? radiusKm,
    int? limit,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _log('API_SERVICE: No current user');
      return [];
    }

    String? idToken;
    try {
      idToken = await user.getIdToken();
    } catch (e) {
      _log('API_SERVICE: Failed to get ID token: $e');
      return [];
    }

    final now = DateTime.now();
    if (_dataCache.containsKey(cacheKey) &&
        _lastRequestTime.containsKey(cacheKey) &&
        now.difference(_lastRequestTime[cacheKey]!).inMinutes <
            _cacheTtlMinutes) {
      return List.from(_dataCache[cacheKey]!);
    }

    _debounceTimer?.cancel();
    final completer = Completer<List<dynamic>>();

    if (cacheKey.startsWith("search_")) {
      _pendingRequests.removeWhere((key, value) => key.startsWith("search_"));
    }

    _pendingRequests[cacheKey] = _PendingRequest(
      completer: completer,
      lat: lat,
      lng: lng,
      category: category,
      searchQuery: searchQuery,
      radiusKm: radiusKm,
      limit: limit,
      idToken: idToken,
    );

    _debounceTimer = Timer(_debounceDelay, () => _flushPendingRequests());

    return completer.future;
  }

  void _flushPendingRequests() {
    final requests = Map<String, _PendingRequest>.from(_pendingRequests);
    _pendingRequests.clear();

    for (final entry in requests.entries) {
      if (entry.key.startsWith("search_")) {
        _performSearchDonations(
          searchQuery: entry.value.searchQuery,
          lat: entry.value.lat,
          lng: entry.value.lng,
          limit: entry.value.limit ?? 20,
          idToken: entry.value.idToken,
          cacheKey: entry.key,
          completer: entry.value.completer,
        );
      } else {
        _performFetchNearbyDonations(
          lat: entry.value.lat ?? 0,
          lng: entry.value.lng ?? 0,
          category: entry.value.category,
          radiusKm: entry.value.radiusKm ?? 10,
          limit: entry.value.limit ?? 10,
          idToken: entry.value.idToken,
          cacheKey: entry.key,
          completer: entry.value.completer,
        );
      }
    }
  }

  Future<void> _performSearchDonations({
    required String? searchQuery,
    required double? lat,
    required double? lng,
    required int limit,
    required String? idToken,
    required String cacheKey,
    required Completer<List<dynamic>> completer,
  }) async {
    try {
      final query = (searchQuery ?? "").toLowerCase().trim();
      debugPrint("API_SERVICE: Fuzzy Search START for query: '$query'");

      final appCheckToken = await _getAppCheckToken();

      final response = await http.post(
        Uri.parse(_searchDonationsUrl),
        headers: {
          "Content-Type": "application/json",
          "X-Firebase-AppCheck": appCheckToken ?? "",
          if (idToken != null) "Authorization": "Bearer $idToken",
        },
        body: jsonEncode({
          "data": {
            if (query.length > 5) "searchQuery": searchQuery,
            "limit": 100,
          },
        }),
      );

      List<dynamic> result = [];
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        dynamic extracted = data['result'];
        if (extracted is Map) {
          extracted =
              extracted['donations'] ??
              extracted['items'] ??
              extracted['results'] ??
              extracted['donations_list'];
        }

        result = extracted is List ? extracted : [];

        if (query.isNotEmpty) {
          result = result.where((item) {
            final title = (item['title'] ?? "").toString().toLowerCase();
            final category = (item['category'] ?? "").toString().toLowerCase();
            final description = (item['description'] ?? "")
                .toString()
                .toLowerCase();

            return title.contains(query) ||
                category.contains(query) ||
                description.contains(query);
          }).toList();
        }

        _dataCache[cacheKey] = result;
        _lastRequestTime[cacheKey] = DateTime.now();
      } else {
        debugPrint(
          "API_SERVICE: Search HTTP ERROR ${response.statusCode}: ${response.body}",
        );
      }

      if (!completer.isCompleted) completer.complete(result);
    } catch (e) {
      debugPrint("API_SERVICE: Search EXCEPTION for '$searchQuery': $e");
      if (!completer.isCompleted) completer.complete([]);
    }
  }

  double _calcDist(double lat1, double lon1, double lat2, double lon2) {
    const R = 6371; // earth radius in km
    final dLat = (lat2 - lat1) * (3.14159265358979323846 / 180);
    final dLon = (lon2 - lon1) * (3.14159265358979323846 / 180);
    final a = (sin(dLat / 2) * sin(dLat / 2)) +
        cos(lat1 * (3.14159265358979323846 / 180)) *
            cos(lat2 * (3.14159265358979323846 / 180)) *
            (sin(dLon / 2) * sin(dLon / 2));
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }

  Future<void> _performFetchNearbyDonations({
    required double lat,
    required double lng,
    required String? category,
    required double radiusKm,
    required int limit,
    required String? idToken,
    required String cacheKey,
    required Completer<List<dynamic>> completer,
  }) async {
    try {
      debugPrint("API_SERVICE: Network fetch START for $cacheKey (Firestore fallback)");

      Query query = FirebaseFirestore.instance.collection('donations');
      
      if (category != null && category.isNotEmpty) {
        query = query.where('category', isEqualTo: category);
        // Include reserved items!
        query = query.where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized']);
      } else {
        // Fallback for View All Everything
        query = query.where('status', whereIn: ['active', 'reserved', 'pending_pickup', 'payment_authorized']);
      }

      // Order by created_at
      query = query.orderBy('created_at', descending: true).limit(100);

      final snapshot = await query.get();

      List<dynamic> result = snapshot.docs.map((doc) {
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
            data['distance'] = _calcDist(lat, lng, itemLat, itemLng);
            data['distance_km'] = data['distance'];
          }
        }
        return data;
      }).toList();

      // Filter by radius if a valid lat/lng was provided
      if (lat != 0 && lng != 0) {
        result = result.where((item) => (item['distance'] ?? 0) <= radiusKm).toList();
      }

      // Sort by distance first, then take limit
      result.sort((a, b) {
        final distA = a['distance'] ?? 999.0;
        final distB = b['distance'] ?? 999.0;
        return distA.compareTo(distB);
      });

      if (result.length > limit) {
        result = result.take(limit).toList();
      }

      _dataCache[cacheKey] = result;
      _lastRequestTime[cacheKey] = DateTime.now();

      if (!completer.isCompleted) {
        completer.complete(result);
      }
    } catch (e) {
      debugPrint("API_SERVICE: Firestore fetch error: $e. Attempting index-free fallback...");
      try {
        final fallbackSnapshot = await FirebaseFirestore.instance
            .collection('donations')
            .orderBy('created_at', descending: true)
            .limit(100)
            .get();

        List<dynamic> fallbackResult = fallbackSnapshot.docs.map((doc) {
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
              data['distance'] = _calcDist(lat, lng, itemLat, itemLng);
              data['distance_km'] = data['distance'];
            }
          }
          return data;
        }).where((item) {
          // Filter status in-memory
          final status = item['status'] ?? '';
          final allowedStatuses = ['active', 'reserved', 'pending_pickup', 'payment_authorized'];
          if (!allowedStatuses.contains(status)) return false;

          // Filter category in-memory
          if (category != null && category.isNotEmpty) {
            if (item['category'] != category) return false;
          }

          return true;
        }).toList();

        // Filter by radius if a valid lat/lng was provided
        if (lat != 0 && lng != 0) {
          fallbackResult = fallbackResult.where((item) => (item['distance'] ?? 0) <= radiusKm).toList();
        }

        // Sort by distance
        fallbackResult.sort((a, b) {
          final distA = a['distance'] ?? 999.0;
          final distB = b['distance'] ?? 999.0;
          return distA.compareTo(distB);
        });

        if (fallbackResult.length > limit) {
          fallbackResult = fallbackResult.take(limit).toList();
        }

        _dataCache[cacheKey] = fallbackResult;
        _lastRequestTime[cacheKey] = DateTime.now();

        if (!completer.isCompleted) {
          completer.complete(fallbackResult);
        }
      } catch (fallbackError) {
        debugPrint("API_SERVICE: Fallback query also failed: $fallbackError");
        if (!completer.isCompleted) completer.complete([]);
      }
    } finally {
      _inflightRequests.remove(cacheKey);
    }
  }

  Future<List<dynamic>> getNotifications() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        debugPrint("API_SERVICE: getNotifications - No user logged in");
        return [];
      }

      // Force refresh token if needed
      final idToken = await user.getIdToken().catchError((e) {
        debugPrint("API_SERVICE: getNotifications - Failed to get token: $e");
        return null;
      });

      if (idToken == null) {
        debugPrint("API_SERVICE: getNotifications - Token is null");
        return [];
      }

      final appCheckToken = await _getAppCheckToken();

      debugPrint("API_SERVICE: getNotifications - Fetching from server...");

      // Add timeout to prevent hanging
      final response = await http
          .post(
            Uri.parse(_notificationsUrl),
            headers: {
              "Content-Type": "application/json",
              "X-Firebase-AppCheck": appCheckToken ?? "",
              "Authorization": "Bearer $idToken",
            },
            body: jsonEncode({"data": {}}),
          )
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              debugPrint("API_SERVICE: getNotifications TIMEOUT");
              throw TimeoutException('Request timed out after 10 seconds');
            },
          );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final result = data['result'] ?? [];
        debugPrint(
          "API_SERVICE: getNotifications SUCCESS - ${result.length} notifications",
        );
        return result is List ? result : [];
      } else if (response.statusCode == 401) {
        debugPrint("API_SERVICE: getNotifications UNAUTHORIZED (401)");
        // App Check might be rejecting - return empty
        return [];
      } else {
        debugPrint("API_SERVICE: getNotifications HTTP ${response.statusCode}");
        return [];
      }
    } on TimeoutException catch (e) {
      debugPrint("API_SERVICE: getNotifications TIMEOUT_EXCEPTION=$e");
      return [];
    } catch (e) {
      debugPrint("API_SERVICE: getNotifications EXCEPTION=$e");
      return [];
    }
  }

  Future<List<dynamic>> getReceivedItems(String tab) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return [];

      final now = DateTime.now();
      if (_lastRequestTime.containsKey(tab) &&
          now.difference(_lastRequestTime[tab]!).inMinutes < 2 &&
          _dataCache.containsKey(tab)) {
        return List.from(_dataCache[tab]!);
      }

      final idToken = await user.getIdToken();
      final appCheckToken = await _getAppCheckToken();

      final response = await http.post(
        Uri.parse(_receivedItemsUrl),
        headers: {
          "Content-Type": "application/json",
          "X-Firebase-AppCheck": appCheckToken ?? "",
          "Authorization": "Bearer $idToken",
        },
        body: jsonEncode({
          "data": {"tab": tab},
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        dynamic resultData;
        if (data['result'] != null) {
          final result = data['result'];
          if (result is List) {
            resultData = result;
          } else if (result is Map) {
            resultData = result['transactions'] ?? result['items'] ?? [];
          }
        }

        final List<dynamic> transactions = resultData is List ? resultData : [];

        // Ensure each transaction has an ID field
        final List<dynamic> transactionsWithIds = transactions.map((tx) {
          if (tx is Map<String, dynamic>) {
            final txId = tx['id'] ?? tx['transactionId'] ?? tx['documentId'];
            if (txId == null) {
              // Generate a fallback ID from donationId + receiverId + timestamp
              final fallbackId = '${tx['donationId']}_${tx['receiverId']}';
              return {...tx, 'id': fallbackId, 'transactionId': fallbackId};
            }
            return {...tx, 'id': txId, 'transactionId': txId};
          }
          return tx;
        }).toList();

        _dataCache[tab] = transactionsWithIds;
        _lastRequestTime[tab] = DateTime.now();
        return transactionsWithIds;
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<List<dynamic>> fetchMultipleCategories({
    required double lat,
    required double lng,
    required List<String> categories,
    required double radiusKm,
    int limit = 10,
    bool forceRefresh = false,
  }) async {
    List<dynamic> combinedDonations = [];
    final results = await Future.wait(
      categories.map(
        (cat) => fetchNearbyDonations(
          lat: lat,
          lng: lng,
          category: cat,
          radiusKm: radiusKm,
          limit: limit,
          forceRefresh: forceRefresh,
        ),
      ),
    );
    for (var list in results) {
      combinedDonations.addAll(list);
    }
    // Re-sort by distance if multiple categories mixed up the order
    combinedDonations.sort((a, b) {
      final distA = a['distance'] ?? 999;
      final distB = b['distance'] ?? 999;
      return distA.compareTo(distB);
    });
    return combinedDonations;
  }

  Future<Map<String, dynamic>> getChatMessages(
    String donationId, {
    int limit = 20,
    String? lastTimestamp,
    String? requesterId,
  }) async {
    try {
      _log('API_SERVICE: === getChatMessages START ===');
      _log('API_SERVICE: donationId = $donationId');
      _log('API_SERVICE: requesterId = $requesterId');
      _log('API_SERVICE: limit = $limit');

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _log('API_SERVICE: No current user');
        return {"messages": [], "hasMore": false, "error": "Not authenticated"};
      }

      String? idToken;
      try {
        idToken = await user.getIdToken();
      } catch (e) {
        _log('API_SERVICE: Failed to get ID token: $e');
        return {
          "messages": [],
          "hasMore": false,
          "error": "Auth token refresh failed",
        };
      }

      final requestBody = {
        "data": {
          "donationId": donationId,
          "limit": limit,
          if (lastTimestamp != null) "lastTimestamp": lastTimestamp,
          if (requesterId != null) "requesterId": requesterId,
        },
      };

      _log('API_SERVICE: Request body = $requestBody');

      final appCheckToken = await _getAppCheckToken();

      final response = await http
          .post(
            Uri.parse(_getChatMessagesUrl),
            headers: {
              "Content-Type": "application/json",
              "X-Firebase-AppCheck": appCheckToken ?? "",
              "Authorization": "Bearer $idToken",
            },
            body: jsonEncode(requestBody),
          )
          .timeout(const Duration(seconds: 30));

      _log('API_SERVICE: Response status = ${response.statusCode}');
      _log('API_SERVICE: Response body = ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final result = data['result'] ?? data;

        return {
          "messages": result['messages'] ?? [],
          "lastTimestamp": result['lastTimestamp'],
          "hasMore": result['hasMore'] ?? false,
        };
      } else {
        _log('API_SERVICE: HTTP ERROR ${response.statusCode}');
        return {
          "messages": [],
          "hasMore": false,
          "error": "HTTP ${response.statusCode}",
        };
      }
    } catch (e, stack) {
      _log('API_SERVICE: getChatMessages ERROR = $e');
      _log('API_SERVICE: Stack = $stack');
      return {"messages": [], "hasMore": false, "error": e.toString()};
    }
  }

  Future<List<dynamic>> getUserChats({String filter = 'all'}) async {
    try {
      _log('API_SERVICE: Calling getUserChats with filter: $filter...');

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _log('API_SERVICE: No current user');
        return [];
      }

      String? idToken;
      try {
        idToken = await user.getIdToken();
      } catch (e) {
        _log('API_SERVICE: Failed to get ID token: $e');
        return [];
      }

      final appCheckToken = await _getAppCheckToken();

      final response = await http
          .post(
            Uri.parse(_getUserChatsUrl),
            headers: {
              "Content-Type": "application/json",
              "X-Firebase-AppCheck": appCheckToken ?? "",
              "Authorization": "Bearer $idToken",
            },
            body: jsonEncode({
              "data": {"filter": filter},
            }),
          )
          .timeout(const Duration(seconds: 30));

      _log('API_SERVICE: getUserChats status = ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final result = data['result'] ?? data;
        final chats = result['chats'] ?? [];
        _log('API_SERVICE: Found ${chats.length} chats');
        return chats;
      } else {
        debugPrint(
          'API_SERVICE: getUserChats HTTP ERROR ${response.statusCode}',
        );
        return [];
      }
    } catch (e, stack) {
      _log('API_SERVICE: getUserChats ERROR: $e');
      _log('API_SERVICE: Stack trace: $stack');
      return [];
    }
  }

  Future<bool> sendMessage(
    String donationId,
    String message, {
    String? requesterId,
  }) async {
    try {
      _log('API_SERVICE: Sending message...');

      final user = FirebaseAuth.instance.currentUser;
      final idToken = await user?.getIdToken();

      if (idToken == null) {
        _log('API_SERVICE: No idToken available');
        return false;
      }

      final appCheckToken = await _getAppCheckToken();

      final response = await http
          .post(
            Uri.parse(_sendMessageUrl),
            headers: {
              "Content-Type": "application/json",
              "X-Firebase-AppCheck": appCheckToken ?? "",
              "Authorization": "Bearer $idToken",
            },
            body: jsonEncode({
              "data": {
                "donationId": donationId,
                "message": message,
                if (requesterId != null) "requesterId": requesterId,
              },
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final result = data['result'] ?? data;
        return result['success'] ?? false;
      }
      return false;
    } catch (e) {
      _log('API_SERVICE: sendMessage ERROR: $e');
      return false;
    }
  }

  Future<bool> markMessageAsRead(String donationId, String messageId) async {
    try {
      final result = await _functions.httpsCallable('markMessageAsRead').call({
        "donationId": donationId,
        "messageId": messageId,
      });
      return result.data['success'] ?? false;
    } catch (e) {
      _log('API_SERVICE: markMessageAsRead ERROR: $e');
      return false;
    }
  }

  Future<bool> archiveChatMessages(String donationId) async {
    try {
      final result = await _functions.httpsCallable('archiveChatMessages').call(
        {"donationId": donationId},
      );
      return result.data['success'] ?? false;
    } catch (e) {
      _log('API_SERVICE: archiveChatMessages ERROR: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> getTransaction(String transactionId) async {
    try {
      _log('API_SERVICE: Calling getTransaction Cloud Function...');
      final result = await _functions.httpsCallable('getTransaction').call({
        "transactionId": transactionId,
      });
      _log('API_SERVICE: getTransaction result: ${result.data}');
      return result.data;
    } catch (e) {
      _log('API_SERVICE: getTransaction ERROR: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getTransactionByDonation(
    String donationId,
  ) async {
    try {
      debugPrint(
        'API_SERVICE: Calling getTransactionByDonation Cloud Function...',
      );
      final result = await _functions
          .httpsCallable('getTransactionByDonation')
          .call({"donationId": donationId});
      debugPrint(
        'API_SERVICE: getTransactionByDonation result: ${result.data}',
      );
      return result.data;
    } catch (e) {
      _log('API_SERVICE: getTransactionByDonation ERROR: $e');
      return null;
    }
  }

  // ============================================
  // USER PROFILE METHODS
  // ============================================

  final String _updateUserProfileUrl =
      "https://updateuserprofile-u6nq5a5ajq-as.a.run.app";
  final String _getMyProfileUrl =
      "https://getmyprofile-u6nq5a5ajq-as.a.run.app";
  final String _getUserProfileUrl =
      "https://getuserprofile-u6nq5a5ajq-as.a.run.app";
  final String _updatePrivacySettingsUrl =
      "https://updateprivacysettings-u6nq5a5ajq-as.a.run.app";

  /// Get current user's complete profile (private view)
  Future<Map<String, dynamic>?> getMyProfile() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        debugPrint("API_SERVICE: getMyProfile - No user logged in");
        return null;
      }

      final idToken = await user.getIdToken();
      final appCheckToken = await _getAppCheckToken();

      final response = await http.post(
        Uri.parse(_getMyProfileUrl),
        headers: {
          "Content-Type": "application/json",
          "X-Firebase-AppCheck": appCheckToken ?? "",
          "Authorization": "Bearer $idToken",
        },
        body: jsonEncode({"data": {}}),
      );

      debugPrint("API_SERVICE: getMyProfile STATUS: ${response.statusCode}");
      debugPrint("API_SERVICE: getMyProfile BODY: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final profile = data['result']?['profile'] as Map<String, dynamic>?;
        debugPrint(
          "API_SERVICE: getMyProfile PROFILE KEYS: ${profile?.keys.toList()}",
        );
        return profile;
      }
      debugPrint("API_SERVICE: getMyProfile HTTP ${response.statusCode}");
      return null;
    } catch (e) {
      debugPrint("API_SERVICE: getMyProfile ERROR: $e");
      return null;
    }
  }

  /// Get public profile of another user
  Future<Map<String, dynamic>?> getUserProfile(String userId) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return null;

      final idToken = await user.getIdToken();
      final appCheckToken = await _getAppCheckToken();

      final response = await http.post(
        Uri.parse(_getUserProfileUrl),
        headers: {
          "Content-Type": "application/json",
          "X-Firebase-AppCheck": appCheckToken ?? "",
          "Authorization": "Bearer $idToken",
        },
        body: jsonEncode({
          "data": {"userId": userId},
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['result']?['profile'] as Map<String, dynamic>?;
      }
      return null;
    } catch (e) {
      debugPrint("API_SERVICE: getUserProfile ERROR: $e");
      return null;
    }
  }

  /// Update user profile
  Future<bool> updateUserProfile({
    String? name,
    String? email,
    String? bloodGroup,
    String? bio,
    String? profilePicture,
  }) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return false;

      final idToken = await user.getIdToken();
      final appCheckToken = await _getAppCheckToken();

      final Map<String, dynamic> data = {};
      if (name != null) data['name'] = name;
      if (email != null) data['email'] = email;
      if (bloodGroup != null) data['bloodGroup'] = bloodGroup;
      if (bio != null) data['bio'] = bio;
      if (profilePicture != null) data['profilePicture'] = profilePicture;

      final response = await http.post(
        Uri.parse(_updateUserProfileUrl),
        headers: {
          "Content-Type": "application/json",
          "X-Firebase-AppCheck": appCheckToken ?? "",
          "Authorization": "Bearer $idToken",
        },
        body: jsonEncode({"data": data}),
      );

      if (response.statusCode == 200) {
        final respData = jsonDecode(response.body);
        return respData['result']?['success'] == true;
      }
      return false;
    } catch (e) {
      debugPrint("API_SERVICE: updateUserProfile ERROR: $e");
      return false;
    }
  }

  /// Update privacy settings
  Future<bool> updatePrivacySettings({
    bool? phoneVisible,
    bool? emailVisible,
    bool? pictureVisible,
  }) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return false;

      final idToken = await user.getIdToken();
      final appCheckToken = await _getAppCheckToken();

      final Map<String, dynamic> data = {};
      if (phoneVisible != null) data['phone_visible'] = phoneVisible;
      if (emailVisible != null) data['email_visible'] = emailVisible;
      if (pictureVisible != null) data['picture_visible'] = pictureVisible;

      final response = await http.post(
        Uri.parse(_updatePrivacySettingsUrl),
        headers: {
          "Content-Type": "application/json",
          "X-Firebase-AppCheck": appCheckToken ?? "",
          "Authorization": "Bearer $idToken",
        },
        body: jsonEncode({"data": data}),
      );

      return response.statusCode == 200;
    } catch (e) {
      debugPrint("API_SERVICE: updatePrivacySettings ERROR: $e");
      return false;
    }
  }

  // ============================================
  // FORUM / COMMUNITY METHODS
  // ============================================

  Future<Map<String, dynamic>> getForumPosts({
    required String city,
    String? category,
    int limit = 10,
    String? lastPostId,
  }) async {
    try {
      // Use Raw HTTP instead of SDK to bypass gRPC issues
      final result = await _callRawHttpFunction(
        url: _getForumPostsUrl,
        data: {
          "city": city,
          if (category != null && category != 'all') "category": category,
          "limit": limit,
          if (lastPostId != null) "lastPostId": lastPostId,
        },
        timeout: const Duration(seconds: 30),
      );
      
      return Map<String, dynamic>.from(result ?? {"posts": [], "hasMore": false});
    } catch (e) {
      debugPrint('API_SERVICE: getForumPosts ERROR: $e');
      return {"posts": [], "hasMore": false};
    }
  }

  Future<Map<String, dynamic>?> getForumPostById(String postId) async {
    try {
      final result = await _callRawHttpFunction(
        url: _getForumPostByIdUrl,
        data: {"postId": postId},
      );
      return result != null ? Map<String, dynamic>.from(result) : null;
    } catch (e) {
      debugPrint('API_SERVICE: getForumPostById ERROR: $e');
      return null;
    }
  }

  Future<String?> createForumPost({
    required String category,
    required String title,
    required String body,
    required String city,
    double? latitude,
    double? longitude,
    List<String> images = const [],
  }) async {
    try {
      final result = await _callRawHttpFunction(
        url: _createForumPostUrl,
        data: {
          "category": category,
          "title": title,
          "body": body,
          "city": city,
          if (latitude != null) "latitude": latitude,
          if (longitude != null) "longitude": longitude,
          if (images.isNotEmpty) "images": images,
        },
        timeout: const Duration(seconds: 60), // Longer timeout for new posts
      );
      
      return result?['postId']?.toString();
    } catch (e) {
      debugPrint('API_SERVICE: createForumPost ERROR: $e');
      rethrow;
    }
  }

  Future<bool> updateForumPost(String postId, Map<String, dynamic> updates) async {
    try {
      await _callRawHttpFunction(
        url: _updateForumPostUrl,
        data: {
          "postId": postId,
          ...updates,
        },
      );
      return true;
    } catch (e) {
      debugPrint('API_SERVICE: updateForumPost ERROR: $e');
      return false;
    }
  }

  Future<bool> deleteForumPost(String postId) async {
    try {
      await _callRawHttpFunction(
        url: _deleteForumPostUrl,
        data: {
          "postId": postId,
          "post_id": postId, // Fallback
        },
      );
      return true;
    } catch (e) {
      debugPrint('API_SERVICE: deleteForumPost ERROR: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> getForumComments({
    required String postId,
    int limit = 20,
    String? lastCommentId,
    String sort = 'newest',
  }) async {
    try {
      final result = await _callRawHttpFunction(
        url: _getForumCommentsUrl,
        data: {
          "postId": postId,
          "post_id": postId, // Fallback
          "limit": limit,
          if (lastCommentId != null) "lastCommentId": lastCommentId,
          if (lastCommentId != null) "last_comment_id": lastCommentId, // Fallback
          "sort": sort,
        },
      );
      return Map<String, dynamic>.from(result ?? {"comments": [], "hasMore": false});
    } catch (e) {
      debugPrint('API_SERVICE: getForumComments ERROR: $e');
      return {"comments": [], "hasMore": false};
    }
  }

  Future<String?> createForumComment({
    required String postId,
    required String body,
    String? parentId,
  }) async {
    try {
      final result = await _callRawHttpFunction(
        url: _createForumCommentUrl,
        data: {
          "postId": postId,
          "post_id": postId, // Fallback
          "body": body,
          if (parentId != null) "parentId": parentId,
          if (parentId != null) "parent_id": parentId, // Fallback
        },
      );
      return result?['commentId']?.toString();
    } catch (e) {
      debugPrint('API_SERVICE: createForumComment ERROR: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> togglePostLike(String postId) async {
    try {
      debugPrint('API_SERVICE: Requesting togglePostLike for $postId...');
      final result = await _callRawHttpFunction(
        url: _toggleForumLikeUrl,
        data: {
          "postId": postId,
          "post_id": postId, // Fallback
        },
      );
      if (result == null) {
        debugPrint('API_SERVICE: togglePostLike returned NULL result');
      } else {
        debugPrint('API_SERVICE: togglePostLike SUCCESS: $result');
      }
      if (result is Map) {
        return Map<String, dynamic>.from(result);
      } else if (result != null) {
        return {}; // Return empty map if it's a boolean 'true' to trigger fallbacks
      }
      return null;
    } catch (e) {
      debugPrint('API_SERVICE: togglePostLike ERROR: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> toggleCommentLike(String postId, String commentId) async {
    try {
      debugPrint('API_SERVICE: Requesting toggleCommentLike for postId=$postId, commentId=$commentId...');
      final result = await _callRawHttpFunction(
        url: _toggleCommentLikeUrl,
        data: {
          "postId": postId,
          "post_id": postId, // Fallback
          "commentId": commentId,
          "comment_id": commentId, // Fallback
        },
      );
      if (result == null) {
        debugPrint('API_SERVICE: toggleCommentLike returned NULL result');
      } else {
        debugPrint('API_SERVICE: toggleCommentLike SUCCESS: $result');
      }
      if (result is Map) {
        return Map<String, dynamic>.from(result);
      } else if (result != null) {
        return {}; // Return empty map if it's a boolean 'true' to trigger fallbacks
      }
      return null;
    } catch (e) {
      debugPrint('API_SERVICE: toggleCommentLike ERROR: $e');
      return null;
    }
  }

  // --- EVENTS API ---

  Future<Map<String, dynamic>> getEvents({
    double? latitude,
    double? longitude,
    required double radiusKm,
    int limit = 20,
  }) async {
    try {
      debugPrint('API_SERVICE: getEvents calling $_getEventsUrl');
      final result = await _callRawHttpFunction(
        url: _getEventsUrl,
        data: {
          if (latitude != null) "latitude": latitude,
          if (longitude != null) "longitude": longitude,
          "radiusKm": radiusKm,
          "limit": limit,
        },
      );
      debugPrint('API_SERVICE: getEvents RAW RESULT TYPE: ${result.runtimeType}');
      debugPrint('API_SERVICE: getEvents RAW RESULT: $result');
      return Map<String, dynamic>.from(result ?? {"events": [], "hasMore": false});
    } catch (e) {
      debugPrint('API_SERVICE: getEvents ERROR: $e');
      return {"events": [], "hasMore": false};
    }
  }

  Future<Map<String, dynamic>?> getEventById({
    required String eventId,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final result = await _callRawHttpFunction(
        url: _getEventByIdUrl,
        data: {
          "eventId": eventId,
          if (latitude != null) "latitude": latitude,
          if (longitude != null) "longitude": longitude,
        },
      );
      return result != null ? Map<String, dynamic>.from(result) : null;
    } catch (e) {
      debugPrint('API_SERVICE: getEventById ERROR: $e');
      return null;
    }
  }

  Future<String?> createEvent({
    required String category,
    required String title,
    required String description,
    required DateTime startAt,
    required DateTime endAt,
    required String locationName,
    required String locationAddress,
    required double latitude,
    required double longitude,
    required bool requireRsvp,
    required double rsvpFee,
    String? coverImageUrl,
  }) async {
    try {
      final payload = {
        "category": category,
        "title": title,
        "description": description,
        "start_at": startAt.toUtc().millisecondsSinceEpoch,
        "end_at": endAt.toUtc().millisecondsSinceEpoch,
        "location_name": locationName,
        "location_address": locationAddress,
        "latitude": latitude,
        "longitude": longitude,
        "require_rsvp": requireRsvp,
        "rsvp_fee": rsvpFee,
        "karma_reward": 5,
        if (coverImageUrl != null) "images": [coverImageUrl],
        if (coverImageUrl != null) "coverImageUrl": coverImageUrl,
        if (coverImageUrl != null) "cover_image_url": coverImageUrl,
        if (coverImageUrl != null) "image": coverImageUrl,
        if (coverImageUrl != null) "imageUrl": coverImageUrl,
        if (coverImageUrl != null) "image_url": coverImageUrl,
      };
      debugPrint('API_SERVICE: createEvent PAYLOAD: $payload');
      final result = await _callRawHttpFunction(
        url: _createEventUrl,
        data: payload,
        timeout: const Duration(seconds: 60),
      );
      debugPrint('API_SERVICE: createEvent RESULT: $result');
      return result?['id']?.toString() ?? result?['eventId']?.toString();
    } catch (e) {
      debugPrint('API_SERVICE: createEvent ERROR: $e');
      rethrow;
    }
  }

  Future<bool> updateEvent(String eventId, Map<String, dynamic> updates) async {
    try {
      await _callRawHttpFunction(
        url: _updateEventUrl,
        data: {
          "eventId": eventId,
          ...updates,
        },
      );
      return true;
    } catch (e) {
      debugPrint('API_SERVICE: updateEvent ERROR: $e');
      return false;
    }
  }

  Future<bool> cancelEvent(String eventId, {String reason = "Cancelled by organizer"}) async {
    try {
      await _callRawHttpFunction(
        url: _cancelEventUrl,
        data: {
          "eventId": eventId,
          "reason": reason,
        },
      );
      return true;
    } catch (e) {
      debugPrint('API_SERVICE: cancelEvent ERROR: $e');
      return false;
    }
  }

  // --- ITEM REQUESTS API ---

  Future<String?> createItemRequest({
    required String itemName,
    required String category,
    required int quantity,
    required String desiredCondition,
    required String reason,
    required String city,
    required double latitude,
    required double longitude,
    required bool notifyOnMatch,
    String? preferredDate,
    String? preferredTime,
  }) async {
    try {
      // Ensure item name is at least 10 characters long to avoid backend validation issues
      String processedItemName = itemName.trim();
      if (processedItemName.length < 10) {
        processedItemName = "$processedItemName Request";
        if (processedItemName.length < 10) {
          processedItemName = processedItemName.padRight(10);
        }
      }

      final payload = {
        "item_name": processedItemName,
        "category": category,
        "quantity": quantity,
        "desired_condition": desiredCondition,
        "reason": reason,
        "city": city,
        "latitude": latitude,
        "longitude": longitude,
        "notify_on_match": notifyOnMatch,
        if (preferredDate != null) "preferred_date": preferredDate,
        if (preferredTime != null) "preferred_time": preferredTime,
      };
      debugPrint('API_SERVICE: createItemRequest PAYLOAD: $payload');
      final result = await _callRawHttpFunction(
        url: _createItemRequestUrl,
        data: payload,
        timeout: const Duration(seconds: 30),
      );
      debugPrint('API_SERVICE: createItemRequest RESULT: $result');
      return result?['requestId']?.toString();
    } catch (e) {
      debugPrint('API_SERVICE: createItemRequest ERROR: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> getItemRequests({
    required double latitude,
    required double longitude,
    String? category,
  }) async {
    debugPrint('API_SERVICE: getItemRequests called with lat=$latitude, lng=$longitude, category=$category');

    // Try Cloud Function first
    try {
      final result = await _callRawHttpFunction(
        url: _getItemRequestsUrl,
        data: {
          "latitude": latitude,
          "longitude": longitude,
          if (category != null) "category": category,
        },
      );
      final map = Map<String, dynamic>.from(result ?? {"requests": [], "hasMore": false});
      final list = map['requests'] as List?;
      debugPrint('API_SERVICE: getItemRequests Cloud Function returned ${list?.length ?? 0} requests');
      if (list != null && list.isNotEmpty) {
        return map;
      }
      // Fall through to Firestore fallback if Cloud Function returns empty
      debugPrint('API_SERVICE: getItemRequests Cloud Function returned empty. Trying Firestore fallback...');
    } catch (e) {
      debugPrint('API_SERVICE: getItemRequests Cloud Function ERROR: $e. Trying Firestore fallback...');
    }

    // Firestore fallback: query multiple collections and field patterns
    try {
      final firestore = FirebaseFirestore.instance;

      // Query dedicated `requests` collection (most likely where createItemRequest stores data)
      final q1 = firestore.collection('requests').limit(100).get();
      // Query dedicated `item_requests` collection (alternate naming)
      final q2 = firestore.collection('item_requests').limit(100).get();
      // Query `donations` with isRequest boolean flag
      final q3 = firestore.collection('donations').where('isRequest', isEqualTo: true).limit(100).get();
      // Query `donations` with is_request boolean flag
      final q4 = firestore.collection('donations').where('is_request', isEqualTo: true).limit(100).get();
      // Query `donations` with category='requests'
      final q5 = firestore.collection('donations').where('category', isEqualTo: 'requests').limit(100).get();
      // Query `donations` with type='request'
      final q6 = firestore.collection('donations').where('type', isEqualTo: 'request').limit(100).get();

      final results = await Future.wait([
        q1.catchError((e) { debugPrint('API_SERVICE: Firestore fallback q1 (requests col) ERROR: $e'); return Future<QuerySnapshot<Map<String, dynamic>>>.error(e); }).then<QuerySnapshot<Map<String, dynamic>>?>((v) => v).catchError((_) => null),
        q2.catchError((e) { debugPrint('API_SERVICE: Firestore fallback q2 (item_requests col) ERROR: $e'); return Future<QuerySnapshot<Map<String, dynamic>>>.error(e); }).then<QuerySnapshot<Map<String, dynamic>>?>((v) => v).catchError((_) => null),
        q3.then<QuerySnapshot<Map<String, dynamic>>?>((v) => v).catchError((_) => null),
        q4.then<QuerySnapshot<Map<String, dynamic>>?>((v) => v).catchError((_) => null),
        q5.then<QuerySnapshot<Map<String, dynamic>>?>((v) => v).catchError((_) => null),
        q6.then<QuerySnapshot<Map<String, dynamic>>?>((v) => v).catchError((_) => null),
      ]);

      final allRequestsMap = <String, Map<String, dynamic>>{};
      final queryLabels = ['requests_col', 'item_requests_col', 'donations_isRequest', 'donations_is_request', 'donations_cat_requests', 'donations_type_request'];

      for (int i = 0; i < results.length; i++) {
        final snapshot = results[i];
        if (snapshot == null) {
          debugPrint('API_SERVICE: Firestore fallback [${queryLabels[i]}] => skipped (error or null)');
          continue;
        }
        debugPrint('API_SERVICE: Firestore fallback [${queryLabels[i]}] => ${snapshot.docs.length} docs');
        for (final doc in snapshot.docs) {
          final data = doc.data();
          data['id'] = doc.id;

          // Calculate distance from user location
          double? itemLat;
          double? itemLng;
          final location = data['location'];
          if (location is GeoPoint) {
            itemLat = location.latitude;
            itemLng = location.longitude;
          } else if (location is Map) {
            itemLat = (location['_latitude'] ?? location['latitude'])?.toDouble();
            itemLng = (location['_longitude'] ?? location['longitude'])?.toDouble();
          }
          // Also check top-level latitude/longitude fields
          itemLat ??= (data['latitude'] as num?)?.toDouble();
          itemLng ??= (data['longitude'] as num?)?.toDouble();

          if (itemLat != null && itemLng != null) {
            data['distance'] = _calcDist(latitude, longitude, itemLat, itemLng);
            data['distance_km'] = data['distance'];
          }
          allRequestsMap[doc.id] = data;
        }
      }

      debugPrint('API_SERVICE: Firestore fallback total unique docs: ${allRequestsMap.length}');
      if (allRequestsMap.isNotEmpty) {
        final sampleDoc = allRequestsMap.values.first;
        debugPrint('API_SERVICE: Firestore fallback sample doc keys: ${sampleDoc.keys.toList()}');
        debugPrint('API_SERVICE: Firestore fallback sample doc status: ${sampleDoc['status']}');
      }

      final requests = allRequestsMap.values.where((item) {
        final status = (item['status'] ?? '').toString().toLowerCase();
        final allowedStatuses = ['active', 'open', 'pending', 'reserved', 'pending_pickup', 'payment_authorized'];
        final isAllowedStatus = allowedStatuses.contains(status);

        if (!isAllowedStatus) {
          debugPrint('API_SERVICE: Filtering out doc ${item['id']} with status=$status');
          return false;
        }

        if (category != null) {
          final matchesCat = item['category']?.toString().toLowerCase() == category.toLowerCase();
          return matchesCat;
        }
        return true;
      }).toList();

      // Sort by created_at descending in memory
      requests.sort((a, b) {
        final dateA = _extractApiDateTime(a);
        final dateB = _extractApiDateTime(b);
        return dateB.compareTo(dateA);
      });

      debugPrint('API_SERVICE: getItemRequests Firestore fallback returning ${requests.length} requests');
      return {"requests": requests, "hasMore": false};
    } catch (innerError, stack) {
      debugPrint('API_SERVICE: getItemRequests Firestore fallback ERROR: $innerError\n$stack');
      return {"requests": [], "hasMore": false};
    }
  }

  Future<Map<String, dynamic>?> getItemRequestById(String requestId) async {
    try {
      final result = await _callRawHttpFunction(
        url: _getItemRequestByIdUrl,
        data: {"requestId": requestId},
      );
      return result != null ? Map<String, dynamic>.from(result) : null;
    } catch (e) {
      debugPrint('API_SERVICE: getItemRequestById ERROR: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> getMyItemRequests({String? status}) async {
    try {
      final result = await _callRawHttpFunction(
        url: _getMyItemRequestsUrl,
        data: {
          if (status != null) "status": status,
        },
      );
      return Map<String, dynamic>.from(result ?? {"requests": [], "hasMore": false});
    } catch (e) {
      debugPrint('API_SERVICE: getMyItemRequests ERROR: $e');
      return {"requests": [], "hasMore": false};
    }
  }

  Future<bool> cancelItemRequest(String requestId) async {
    try {
      await _callRawHttpFunction(
        url: _cancelItemRequestUrl,
        data: {"requestId": requestId},
      );
      return true;
    } catch (e) {
      debugPrint('API_SERVICE: cancelItemRequest ERROR: $e');
      return false;
    }
  }

  /// Raw check for connectivity to Google APIs bypassing the Firebase SDK
  Future<bool> checkFirebaseReachability() async {
    try {
      final response = await http.get(
        Uri.parse('https://firestore.googleapis.com/google.firestore.v1.Firestore/GetDocument'),
      ).timeout(const Duration(seconds: 5));
      // Even a 404 or 403 means we reached the server (DNS resolved)
      return response.statusCode != 0;
    } catch (_) {
      return false;
    }
  }
}

/// Helper to extract DateTime from multiple date field formats robustly in API Service
DateTime _extractApiDateTime(Map<String, dynamic> item) {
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
