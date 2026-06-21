import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

class GeolocationService {
  /// Checks and requests location permissions.
  /// Returns true if permissions are granted, false otherwise.
  static Future<bool> checkAndRequestPermission() async {
    // Check if location services are enabled
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      // Location services are not enabled don't continue
      return false;
    }

    // Check permission status
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return false;
    }

    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  /// Gets the current position of the device.
  /// Tries to return last known position first for speed, then high accuracy.
  static Future<Position?> getCurrentPosition() async {
    bool hasPermission = await checkAndRequestPermission();
    if (!hasPermission) return null;

    try {
      // 1. Try to get last known position first (fastest)
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        // Return last known immediately for fast UI feedback
        // The calling widget can then call this again for high accuracy if needed
        return lastKnown;
      }

      // 2. Otherwise get high accuracy position (slower but precise)
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
        timeLimit: const Duration(seconds: 10),
      );
    } catch (e) {
      return null;
    }
  }
}
