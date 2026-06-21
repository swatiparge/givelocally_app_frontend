import 'package:cloud_firestore/cloud_firestore.dart';

/// Process-wide cache for `users/{uid}` document lookups.
///
/// List screens (home feed, blood request cards) each resolve a donor/requester
/// name by uid per card. Without this cache the same uid gets re-fetched from
/// Firestore on every rebuild and every card showing that uid, turning a single
/// list query into N extra reads. This dedupes concurrent fetches for the same
/// uid and reuses the result for a short TTL.
class UserDocCache {
  static final Map<String, Future<DocumentSnapshot?>> _inFlight = {};
  static final Map<String, DateTime> _fetchedAt = {};
  static const Duration _ttl = Duration(minutes: 5);

  static Future<DocumentSnapshot?> get(String uid) {
    if (uid.isEmpty) return Future.value(null);

    final fetchedAt = _fetchedAt[uid];
    final cached = _inFlight[uid];
    if (cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < _ttl) {
      return cached;
    }

    final future =
        FirebaseFirestore.instance.collection('users').doc(uid).get();
    _inFlight[uid] = future;
    _fetchedAt[uid] = DateTime.now();
    return future;
  }
}
