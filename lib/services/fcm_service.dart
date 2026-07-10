import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/notification_provider.dart';

/// Background message handler - must be top-level function
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('FCM: Background message received: ${message.messageId}');
  debugPrint('FCM: Notification: ${message.notification?.title}');
  debugPrint('FCM: Data: ${message.data}');

  // 🔥 Prevent duplication! If the message contains a 'notification' payload, 
  // the Android/iOS OS will automatically display it in the system tray. 
  // We should ONLY manually trigger flutter_local_notifications if it's a data-only push.
  if (message.notification != null) {
    debugPrint('FCM: Background message has notification payload. OS will display it automatically.');
    return;
  }

  try {
    final FlutterLocalNotificationsPlugin localNotifications =
        FlutterLocalNotificationsPlugin();

    const androidDetails = AndroidNotificationDetails(
      'high_importance_channel',
      'GiveLocally Notifications',
      channelDescription: 'Notifications for GiveLocally app',
      importance: Importance.max,
      priority: Priority.max,
      icon: '@mipmap/ic_launcher',
      largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
      color: const Color(0xFF2D8C50),
      playSound: true,
      enableVibration: true,
      showWhen: true,
      channelAction: AndroidNotificationChannelAction.createIfNotExists,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.message,
      visibility: NotificationVisibility.public,
    );

    const iOSDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iOSDetails,
    );

    await localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000).toInt(),
      message.notification?.title ?? 'New Notification',
      message.notification?.body ?? '',
      details,
      payload: message.data.toString(),
    );

    debugPrint('✅ FCM: Background notification shown successfully');
  } catch (e) {
    debugPrint('❌ FCM: Error showing background notification: $e');
  }
}

/// FCM Service for managing Firebase Cloud Messaging
class FcmService {
  // Singleton pattern
  static final FcmService _instance = FcmService._internal();
  factory FcmService() => _instance;
  FcmService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  // Local notifications plugin
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // Global key to show snackbars when app is in foreground
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  String? _currentToken;
  String? get currentToken => _currentToken;

  bool _isAvailable = true;
  bool get isAvailable => _isAvailable;

  // Guards against the listener-registration block running more than once.
  // initialize() used to be called from multiple places (main.dart at
  // startup, and on every auth-state change in AuthService) and re-ran this
  // whole block each time, stacking up duplicate onMessage/onMessageOpenedApp
  // /onTokenRefresh subscriptions with nothing ever cancelling the old ones.
  // Each incoming push then got handled once per stacked listener, which is
  // why a single pickup/chat notification was being shown 3-4x. Now this
  // runs exactly once per app process; subsequent calls just resync the
  // token for whichever user is currently signed in.
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) {
      debugPrint('FCM: Already initialized, skipping listener setup (re-syncing token only).');
      await _syncTokenWithRetry();
      return;
    }
    _initialized = true;
    debugPrint('FCM: Initializing...');

    try {
      // 1. Initialize local notifications
      await _initializeLocalNotifications();

      // 2. Setup background message handler FIRST
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );

      // 3. Setup listeners BEFORE anything else
      _messaging.onTokenRefresh.listen(_onTokenRefresh);
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

      // 4. Request permissions EARLY
      await _requestPermissions();

      // 5. Get token IMMEDIATELY after permissions
      await _syncTokenWithRetry();

      // 6. Auth State Listener
      FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user != null) {
          debugPrint(
            'FCM: User authenticated (${user.uid}), triggering sync...',
          );
          _syncToken();
        }
      });

      // 7. Check if app was opened from a notification
      await _checkInitialMessage();

      debugPrint('FCM: Initialization complete');
    } catch (e) {
      debugPrint('⚠️ FCM: Initialization failed (non-fatal): $e');
      _isAvailable = false;
    }
  }

  /// Initialize local notifications for foreground alerts
  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
      defaultPresentAlert: true,
      defaultPresentBadge: true,
      defaultPresentSound: true,
    );

    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    try {
      final initialized = await _localNotifications.initialize(
        settings,
        onDidReceiveNotificationResponse: (response) {
          debugPrint('Local notification tapped: ${response.payload}');
          if (response.payload != null) {
            try {
              final data =
                  jsonDecode(response.payload!) as Map<String, dynamic>;
              _handleNotificationNavigation(data);
            } catch (e) {
              debugPrint('FCM: Error parsing notification payload: $e');
            }
          }
        },
      );

      debugPrint('FCM: Local notifications initialized: $initialized');

      if (Platform.isAndroid) {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();

        if (androidPlugin != null) {
          const androidChannel = AndroidNotificationChannel(
            'high_importance_channel',
            'GiveLocally Notifications',
            description: 'Notifications for GiveLocally app',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            showBadge: true,
            enableLights: true,
          );

          await androidPlugin.createNotificationChannel(androidChannel);
          debugPrint('FCM: Android notification channel created');

          final granted = await androidPlugin.requestNotificationsPermission();
          debugPrint('FCM: Android notification permission granted: $granted');
        }
      }

      if (Platform.isIOS) {
        final iosPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();

        if (iosPlugin != null) {
          final granted = await iosPlugin.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          );
          debugPrint('FCM: iOS notification permission granted: $granted');
        }
      }
    } catch (e, stackTrace) {
      debugPrint('❌ FCM: Error initializing local notifications: $e');
      debugPrint('StackTrace: $stackTrace');
    }
  }

  Future<void> _requestPermissions() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      debugPrint('FCM: Permission status: ${settings.authorizationStatus}');

      // Request local notification permissions
      if (Platform.isAndroid) {
        await _localNotifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else if (Platform.isIOS) {
        await _localNotifications
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      }

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('FCM: Permissions authorized, syncing token...');
        await _syncToken();
      }
    } catch (e) {
      debugPrint('⚠️ FCM: Error requesting permissions: $e');
    }
  }

  Future<void> _syncTokenWithRetry() async {
    int attempts = 0;
    const maxAttempts = 3;

    while (attempts < maxAttempts) {
      try {
        final success = await _syncToken();
        if (success) {
          _isAvailable = true;
          return;
        }
        attempts++;
        debugPrint('⚠️ FCM: Token sync attempt $attempts returned no token');
      } catch (e) {
        attempts++;
        debugPrint(
          '⚠️ FCM: Token sync attempt $attempts failed with error: $e',
        );
      }

      if (attempts < maxAttempts) {
        await Future.delayed(Duration(seconds: attempts * 2));
      }
    }
    _isAvailable = false;
  }

  Future<bool> _syncToken() async {
    try {
      _currentToken = await _messaging.getToken();

      if (_currentToken != null && _currentToken!.isNotEmpty) {
        final displayToken = _currentToken!.length > 15
            ? '${_currentToken!.substring(0, 15)}...'
            : _currentToken;
        debugPrint('FCM: Token retrieved: $displayToken');

        await _sendTokenToServer(_currentToken!);
        return true;
      }

      debugPrint('⚠️ FCM: Token retrieved is null or empty');
      return false;
    } catch (e) {
      debugPrint('⚠️ FCM: Error getting token: $e');
      return false;
    }
  }

  Future<void> _onTokenRefresh(String token) async {
    debugPrint('FCM: Token refreshed by system');
    final oldToken = _currentToken;
    _currentToken = token;
    if (token.isNotEmpty) {
      // Drop the stale token before adding the new one. Without this,
      // `fcm_tokens` only ever grows (arrayUnion never removes anything),
      // and if the backend sends a push to every token in that array,
      // leftover dead tokens for this same install are a separate way to
      // end up with multiple deliveries for one logical event.
      await _removeStaleToken(oldToken, token);
      await _sendTokenToServer(token);
    }
  }

  Future<void> _removeStaleToken(String? oldToken, String newToken) async {
    if (oldToken == null || oldToken.isEmpty || oldToken == newToken) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'fcm_tokens': FieldValue.arrayRemove([oldToken]),
      });
    } catch (e) {
      debugPrint('⚠️ FCM: Failed to remove stale token: $e');
    }
  }

  Future<void> _sendTokenToServer(String token) async {
    if (token.isEmpty) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      debugPrint(
        'FCM: No user logged in, token saved locally but not synced to Firestore',
      );
      return;
    }

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'fcm_tokens': FieldValue.arrayUnion([token]),
        'lastTokenUpdate': FieldValue.serverTimestamp(),
        'fcmPlatform': Platform.operatingSystem,
        'fcm_token_debug': token,
      }, SetOptions(merge: true));

      debugPrint(
        '✅ FCM: Token successfully pushed to Firestore for user ${user.uid}',
      );
    } catch (e) {
      debugPrint('⚠️ FCM: Firestore token sync failed: $e');
    }
  }

  // Safety net against showing the same push twice, independent of the
  // initialize()-idempotency fix above. The in-app list already dedups by
  // message id (see NotificationNotifier.addNotification), but the system
  // tray notification had no such guard — _showSystemNotification used a
  // freshly-generated numeric id per call, so any duplicate delivery of the
  // same RemoteMessage stacked up as separate tray notifications instead of
  // being recognized as "already shown".
  static final List<String> _recentlyShownMessageIds = [];
  static const int _recentIdCacheSize = 20;

  bool _isDuplicateMessage(RemoteMessage message) {
    final id = message.messageId;
    if (id == null || id.isEmpty) return false;
    if (_recentlyShownMessageIds.contains(id)) return true;
    _recentlyShownMessageIds.add(id);
    if (_recentlyShownMessageIds.length > _recentIdCacheSize) {
      _recentlyShownMessageIds.removeAt(0);
    }
    return false;
  }

  void _handleForegroundMessage(RemoteMessage message) {
    debugPrint('📩 FCM: Foreground message received: ${message.messageId}');
    debugPrint('📩 FCM: Data: ${message.data}');
    debugPrint(
      '📩 FCM: Notification: ${message.notification?.title} - ${message.notification?.body}',
    );

    if (_isDuplicateMessage(message)) {
      debugPrint('FCM: Duplicate message id ${message.messageId}, skipping.');
      return;
    }

    // 1. Add to provider (for in-app notification list)
    _addNotificationToProvider(message);

    // 2. Show system notification (even when app is in foreground)
    _showSystemNotification(message);

    // ✅ Removed: Stream controller to prevent duplicate processing
    // Notification is now handled only via _addNotificationToProvider
  }

  /// Show system-level notification when app is in foreground
  Future<void> _showSystemNotification(RemoteMessage message) async {
    final title = message.notification?.title ?? 'New Notification';
    final body = message.notification?.body ?? '';
    final data = message.data;

    debugPrint('🔔 Showing system notification: $title - $body');

    try {
      final androidDetails = AndroidNotificationDetails(
        'high_importance_channel',
        'GiveLocally Notifications',
        channelDescription: 'Notifications for GiveLocally app',
        importance: Importance.max,
        priority: Priority.max,
        icon: '@mipmap/ic_launcher',
        largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        color: const Color(0xFF2D8C50),
        playSound: true,
        enableVibration: true,
        showWhen: true,
        channelAction: AndroidNotificationChannelAction.createIfNotExists,
        fullScreenIntent: true,
        category: AndroidNotificationCategory.message,
        visibility: NotificationVisibility.public,
      );

      const iOSDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      );

      final details = NotificationDetails(
        android: androidDetails,
        iOS: iOSDetails,
      );

      final notificationId = DateTime.now().millisecondsSinceEpoch
          .remainder(100000)
          .toInt();

      await _localNotifications.show(
        notificationId,
        title,
        body,
        details,
        payload: jsonEncode(data),
      );

      debugPrint(
        '✅ FCM: Local notification shown successfully (ID: $notificationId)',
      );
    } catch (e, stackTrace) {
      debugPrint('❌ FCM: Error showing local notification: $e');
      debugPrint('StackTrace: $stackTrace');
    }
  }

  void _addNotificationToProvider(RemoteMessage message) {
    debugPrint('🔍 === NOTIFICATION RECEIVED ===');
    debugPrint('Message ID: ${message.messageId}');
    debugPrint('Notification Title: ${message.notification?.title}');
    debugPrint('Notification Body: ${message.notification?.body}');
    debugPrint('Data Keys: ${message.data.keys.toList()}');
    debugPrint('Data Values: ${message.data}');

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        debugPrint('❌ FCM: No current user, skipping notification');
        return;
      }

      final notificationType = message.data['type']?.toString() ?? '';
      final senderId =
          message.data['senderId']?.toString() ??
          message.data['userId']?.toString() ??
          '';
      final donorId = message.data['donorId']?.toString() ?? '';
      final receiverId = message.data['receiverId']?.toString() ?? '';

      debugPrint('📩 FCM: Processing notification');
      debugPrint(' Type: $notificationType');
      debugPrint(' Sender: ${senderId.isEmpty ? "NOT PROVIDED" : senderId}');
      debugPrint(' Donor: ${donorId.isEmpty ? "NOT PROVIDED" : donorId}');
      debugPrint(
        ' Receiver: ${receiverId.isEmpty ? "NOT PROVIDED" : receiverId}',
      );
      debugPrint(' Current User: ${currentUser.uid}');

      // Filter: Skip self chat messages
      if (notificationType == 'chat' ||
          notificationType == 'message' ||
          notificationType == 'new_message') {
        if (senderId.isNotEmpty && senderId == currentUser.uid) {
          debugPrint('FCM: Skipping self chat message');
          return;
        }
      }

      // Filter: Skip reservation if I'm the receiver
      if (notificationType == 'reservation') {
        if (receiverId.isNotEmpty && receiverId == currentUser.uid) {
          debugPrint(
            'FCM: Skipping reservation notification (I am the receiver)',
          );
          return;
        }
      }

      // Filter: Skip nearby donation if I'm the donor
      if (notificationType == 'nearby_donation') {
        if (donorId.isNotEmpty && donorId == currentUser.uid) {
          debugPrint('FCM: Skipping nearby donation (own donation)');
          return;
        }
      }

      debugPrint('✅ FCM: Letting notification through');

      final notificationData = {
        'id':
            message.messageId ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        'title':
            message.notification?.title ??
            message.data['title'] ??
            'New Notification',
        'body': message.notification?.body ?? message.data['body'] ?? '',
        'type': notificationType,
        'donationId': message.data['donationId'],
        'senderId': senderId,
        'donorId': donorId,
        'receiverId': receiverId,
        'userName':
            message.data['userName'] ??
            message.data['senderName'] ??
            message.data['donorName'],
        'timestamp': DateTime.now().toIso8601String(),
        'isRead': false,
        ...message.data,
      };

      debugPrint(
        'FCM: Adding notification - id: ${notificationData['id']}, type: ${notificationData['type']}, title: ${notificationData['title']}',
      );

      _addToQueue(notificationData);
      _processNotificationQueue();

      debugPrint('FCM: ✅ Notification queued and processed');
    } catch (e, stackTrace) {
      debugPrint('FCM: Error adding notification to provider: $e');
      debugPrint('FCM: Stack trace: $stackTrace');
    }
  }

  // Queue for notifications when provider is not yet available
  static final List<Map<String, dynamic>> _notificationQueue = [];
  static const int _maxQueueSize = 100; // Prevent memory leak
  // NOTE: held strongly, not via WeakReference. NotificationListenerWidget
  // wraps the whole app and lives for the entire session, explicitly
  // clearing this in its own dispose() — a weak reference here only risks
  // the ref being collected while the widget is still mounted, silently
  // dropping incoming notifications with no error.
  static WidgetRef? _globalRef;

  static void setGlobalRef(WidgetRef ref) {
    _globalRef = ref;
    _processNotificationQueue();
  }

  static void clearGlobalRef() {
    _globalRef = null;
    debugPrint('FCM: Global ref cleared');
  }

  static void _addToQueue(Map<String, dynamic> notification) {
    // Prevent queue from growing indefinitely
    if (_notificationQueue.length >= _maxQueueSize) {
      _notificationQueue.removeAt(0); // FIFO eviction
    }
    _notificationQueue.add(notification);
  }

  static void _processNotificationQueue() {
    final ref = _globalRef;
    if (ref == null) {
      debugPrint('FCM: _globalRef is null or invalid, cannot process yet');
      return;
    }

    debugPrint(
      'FCM: Processing ${_notificationQueue.length} queued notifications',
    );

    while (_notificationQueue.isNotEmpty) {
      final notification = _notificationQueue.removeAt(0);
      try {
        debugPrint(
          'FCM: Adding notification ${notification['id']} to provider',
        );
        ref
            .read(notificationNotifierProvider.notifier)
            .addNotification(notification);
        debugPrint('FCM: ✅ Successfully added notification');
      } catch (e) {
        debugPrint('FCM: ❌ Error processing notification: $e');
      }
    }
  }

  void _handleNotificationTap(RemoteMessage message) {
    debugPrint('FCM: Notification tapped (background)');
    _handleNotificationNavigation(message.data);
  }

  Future<void> _checkInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    if (message != null) {
      // ✅ FIX: Queue initial message instead of processing immediately
      // Navigation will happen after widget tree is built
      _pendingInitialMessage = message;
      debugPrint('FCM: Initial message queued for later navigation');
    }
  }

  // Store pending initial message for navigation after widget tree is ready
  static RemoteMessage? _pendingInitialMessage;

  /// Process pending initial message - call this after widget tree is built
  void processPendingInitialMessage() {
    if (_pendingInitialMessage != null) {
      debugPrint('FCM: Processing pending initial message');
      _handleNotificationNavigation(_pendingInitialMessage!.data);
      _pendingInitialMessage = null;
    }
  }

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  void _handleNotificationNavigation(Map<String, dynamic> data) {
    debugPrint('FCM: Handling navigation for data: $data');

    final String? donationId = data['donationId'];
    final String type = data['type'] ?? '';

    if (donationId == null) return;

    final BuildContext? context = navigatorKey.currentContext;
    if (context == null) {
      debugPrint('FCM: No context available for navigation');
      return;
    }

    final router = GoRouter.of(context);

    switch (type) {
      case 'chat':
      case 'message':
        router.push(
          '/chat/$donationId',
          extra: {
            'donationId': donationId,
            'itemName': data['itemName'] ?? 'Item',
            'itemImage': data['itemImage'],
          },
        );
        break;
      case 'donation_listed':
      case 'donation_reserved':
      case 'reservation':
      case 'acceptance':
      case 'payment':
      case 'pickup_code':
        router.push(
          '/donation-detail',
          extra: {
            'id': donationId,
            'title': data['title'] ?? 'Donation Details',
            ...data,
          },
        );
        break;
      default:
        router.push(
          '/donation-detail',
          extra: {
            'id': donationId,
            'title': data['title'] ?? 'Donation Details',
            ...data,
          },
        );
    }
  }

  Future<void> deleteToken() async {
    if (!_isAvailable) return;
    try {
      await _messaging.deleteToken();
      _currentToken = null;
      debugPrint('FCM: Token deleted');
    } catch (e) {
      debugPrint('⚠️ FCM: Error deleting token: $e');
    }
  }

  void dispose() {
    // Stream controller removed - no cleanup needed
    debugPrint('FCM: Service disposed');
  }
}
