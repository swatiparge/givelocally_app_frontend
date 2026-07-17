import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// App Check Configuration
///
/// Debug: Uses debug token (for development)
/// Production: Uses Play Integrity (for Play Store)
class AppCheckConfig {
  static bool _isInitialized = false;
  static bool get isInitialized => _isInitialized;

  static Future<void> initialize() async {
    try {
      if (kDebugMode) {
        // Development: Use debug provider
        debugPrint('🛠️ App Check: Initializing in DEBUG mode...');
        
        await FirebaseAppCheck.instance
            .activate(
              androidProvider: AndroidProvider.debug,
              appleProvider: AppleProvider.debug,
            );

        // Retrieve and print the token with clear instructions
        try {
          final token = await FirebaseAppCheck.instance.getToken();
          
          debugPrint('***************************************************');
          debugPrint('🔥 FIREBASE APP CHECK DEBUG TOKEN 🔥');
          debugPrint('Token: $token');
          debugPrint('***************************************************');
          debugPrint('👉 ACTION REQUIRED:');
          debugPrint('1. Copy the token above.');
          debugPrint('2. Go to Firebase Console > App Check > Apps.');
          debugPrint('3. Select your Android or iOS app > Manage debug tokens.');
          debugPrint('4. Add this token to ensure Auth works in Debug mode.');
          debugPrint('***************************************************');
          
          if (token == null || token.isEmpty) {
            debugPrint('⚠️ App Check: Token is empty. Check if Play Services are available.');
          }
        } catch (e) {
          debugPrint('❌ App Check: Failed to retrieve debug token. Potential fixes:');
          debugPrint('   1. Ensure App Check API is enabled in Google Cloud Console.');
          debugPrint('   2. Verify API Key restrictions allow Firebase App Check API.');
          debugPrint('   3. Ensure the Debug Secret (from logcat) is added to Firebase Console.');
          debugPrint('   Error Details: $e');
        }
      } else {
        // Production/Internal Testing: Use Play Integrity
        debugPrint('🚀 App Check: Initializing in PRODUCTION mode...');
        await FirebaseAppCheck.instance
            .activate(
              androidProvider: AndroidProvider.playIntegrity,
              appleProvider: AppleProvider.deviceCheck,
            );
      }

      _isInitialized = true;
      debugPrint('✅ App Check: Activation sequence complete');
    } catch (e) {
      _isInitialized = false;
      debugPrint('⚠️ App Check: Initialization error: $e');
    }
  }
}

class TimeoutException implements Exception {
  final String message;
  TimeoutException(this.message);
  @override
  String toString() => 'TimeoutException: $message';
}
