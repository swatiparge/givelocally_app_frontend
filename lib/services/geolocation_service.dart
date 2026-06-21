import 'package:geolocator/geolocator.dart';

class GeolocationService {
  static Position? _cachedPosition;
  static DateTime? _cachedAt;
  static const Duration _cacheTtl = Duration(minutes: 2);

  static Future<bool> ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return false;
    }

    return true;
  }

  /// Returns a position, reusing a recent cached fix when available so
  /// multiple screens don't each trigger their own GPS lookup.
  static Future<Position?> getCurrentPosition({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedPosition != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < _cacheTtl) {
      return _cachedPosition;
    }

    final ok = await ensurePermission();
    if (!ok) return null;

    // 1. Try a fresh high-accuracy fix, bounded so we never hang indefinitely.
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      _cachedPosition = position;
      _cachedAt = DateTime.now();
      return position;
    } catch (_) {
      // 2. Fall back to last-known position if a fresh fix times out or fails.
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        _cachedPosition = lastKnown;
        _cachedAt = DateTime.now();
      }
      return lastKnown;
    }
  }
}
