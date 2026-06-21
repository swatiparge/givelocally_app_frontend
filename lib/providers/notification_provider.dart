// lib/providers/notification_provider.dart
// Riverpod State Management for Notifications with FCM

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/fcm_service.dart';
import '../services/api_service.dart';

/// Provider for FcmService instance
final fcmServiceProvider = Provider<FcmService>((ref) {
  return FcmService();
});

/// Notification state model
class NotificationState {
  final List<Map<String, dynamic>> notifications;
  final bool isLoading;
  final String? error;
  final int unreadCount;
  final bool hasNewNotification;

  const NotificationState({
    this.notifications = const [],
    this.isLoading = false,
    this.error,
    this.unreadCount = 0,
    this.hasNewNotification = false,
  });

  NotificationState copyWith({
    List<Map<String, dynamic>>? notifications,
    bool? isLoading,
    String? error,
    int? unreadCount,
    bool? hasNewNotification,
  }) {
    return NotificationState(
      notifications: notifications ?? this.notifications,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      unreadCount: unreadCount ?? this.unreadCount,
      hasNewNotification: hasNewNotification ?? this.hasNewNotification,
    );
  }
}

/// Notification notifier for managing notification state
class NotificationNotifier extends StateNotifier<NotificationState> {
  StreamSubscription? _notificationsSubscription;
  StreamSubscription<User?>? _authSubscription;
  String? _streamUid;

  NotificationNotifier() : super(const NotificationState()) {
    _initStream();

    // Re-subscribe whenever the signed-in user changes (login, logout,
    // switching accounts, or auth restoring after a cold start). Without
    // this, if this provider is first created before Firebase Auth has
    // restored its session, the Firestore stream never starts and the
    // in-app notification list stays empty for the rest of that session.
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((
      user,
    ) {
      if (user?.uid != _streamUid) {
        _initStream();
      }
    });
  }

  /// Fetch notifications from backend and merge with existing state
  Future<void> fetchBackendNotifications() async {
    setLoading(true);
    try {
      final api = ApiService();
      final backend = await api.getNotifications();
      if (backend is List) {
        // Ensure each notification has an 'id'
        final List<Map<String, dynamic>> backendNotifications = backend.map((n) {
          if (n is Map<String, dynamic>) {
            return Map<String, dynamic>.from(n);
          }
          return <String, dynamic>{};
        }).toList();
        setNotifications(backendNotifications);
      } else {
        setNotifications([]);
      }
    } catch (e) {
      setError(e.toString());
    }
    setLoading(false);
  }

  void _initStream() {
    final user = FirebaseAuth.instance.currentUser;
    _notificationsSubscription?.cancel();
    _streamUid = user?.uid;

    if (user == null) {
      debugPrint('NOTIFICATION_PROVIDER: No user, skipping stream init');
      // Clear out any previous user's notifications so they don't leak
      // into the next signed-in session.
      state = const NotificationState();
      return;
    }

    debugPrint('NOTIFICATION_PROVIDER: Initializing Firestore Stream for user ${user.uid}');

    _notificationsSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('notifications')
        .orderBy('timestamp', descending: true)
        .limit(100)
        .snapshots()
        .listen(
      (snapshot) {
        debugPrint('NOTIFICATION_PROVIDER: Stream received ${snapshot.docs.length} docs');
        final notifications = snapshot.docs.map((doc) {
          final data = doc.data();
          return {
            ...data,
            'id': doc.id,
            'timestamp': (data['createdAt'] as Timestamp?)?.toDate().toIso8601String() 
                ?? (data['timestamp'] is Timestamp 
                    ? (data['timestamp'] as Timestamp).toDate().toIso8601String() 
                    : data['timestamp']),
          };
        }).toList();
        
        setNotifications(notifications);
      },
      onError: (error) {
        debugPrint('NOTIFICATION_PROVIDER: Stream Error: $error');
        setError(error.toString());
      },
    );
  }

  /// Set loading state
  void setLoading(bool loading) {
    state = state.copyWith(isLoading: loading);
  }

  /// Set notifications list - MERGES with existing FCM notifications
  void setNotifications(List<Map<String, dynamic>> backendNotifications) {
    // Merge backend notifications with existing ones
    // Backend notifications take precedence for existing entries
    final mergedNotifications = <Map<String, dynamic>>[];
    final processedIds = <String>{};

    // First, add backend notifications
    for (final notification in backendNotifications) {
      final id = notification['id']?.toString() ?? '';
      if (id.isNotEmpty) {
        mergedNotifications.add(notification);
        processedIds.add(id);
      }
    }

    // Then, add local FCM notifications that aren't in backend
    for (final notification in state.notifications) {
      final id = notification['id']?.toString() ?? '';
      if (id.isNotEmpty && !processedIds.contains(id)) {
        mergedNotifications.add(notification);
      }
    }

    // Sort by timestamp (newest first)
    mergedNotifications.sort((a, b) {
      final aTime = _parseTimestamp(a['timestamp']);
      final bTime = _parseTimestamp(b['timestamp']);
      return bTime.compareTo(aTime);
    });

    final unread = mergedNotifications
        .where((n) => !(n['isRead'] ?? n['is_read'] ?? false))
        .length;
    state = state.copyWith(
      notifications: mergedNotifications,
      unreadCount: unread,
      isLoading: false,
      error: null,
    );
  }

  /// Helper to parse various timestamp formats
  DateTime _parseTimestamp(dynamic timestamp) {
    if (timestamp == null) return DateTime(1970);
    if (timestamp is DateTime) return timestamp;
    if (timestamp is Timestamp) return timestamp.toDate();
    if (timestamp is String) {
      return DateTime.tryParse(timestamp) ?? DateTime(1970);
    }
    if (timestamp is int) {
      return DateTime.fromMillisecondsSinceEpoch(timestamp);
    }
    return DateTime(1970);
  }

  /// Add a new notification (from FCM) - PREVENTS DUPLICATES and PERSISTS TO FIRESTORE
  void addNotification(Map<String, dynamic> notification) {
    final notificationId = notification['id']?.toString() ?? '';
    final senderId =
        notification['senderId']?.toString() ??
        notification['userId']?.toString() ??
        '';

    // Check for duplicates by ID
    if (notificationId.isNotEmpty) {
      final exists = state.notifications.any(
        (n) => n['id']?.toString() == notificationId,
      );
      if (exists) {
        debugPrint(
          'NOTIFICATION_PROVIDER: Skipping duplicate notification: $notificationId',
        );
        return;
      }
    }

    // Also check for duplicates by content (same sender + same message + within 5 seconds)
    final messageBody = notification['body']?.toString() ?? '';
    final now = DateTime.now();
    final isDuplicate = state.notifications.any((n) {
      final existingBody = n['body']?.toString() ?? '';
      final existingSender =
          n['senderId']?.toString() ?? n['userId']?.toString() ?? '';
      final existingTime = _parseTimestamp(n['timestamp']);
      final timeDiff = now.difference(existingTime).inSeconds.abs();

      return existingBody == messageBody &&
          existingSender == senderId &&
          timeDiff < 5; // Within 5 seconds
    });

    if (isDuplicate) {
      debugPrint('NOTIFICATION_PROVIDER: Skipping duplicate by content');
      return;
    }

    // Add to in-memory state immediately
    final updated = [notification, ...state.notifications];
    state = state.copyWith(
      notifications: updated,
      unreadCount: state.unreadCount + 1,
      hasNewNotification: true,
    );
    debugPrint(
      'NOTIFICATION_PROVIDER: Added notification: ${notification['id']}',
    );

    // NOTE: We deliberately do NOT write this notification to Firestore from
    // here. `users/{uid}/notifications` denies client create/delete (see
    // firestore.rules) — persistence is the backend's job (Cloud Functions
    // call `persistNotification()` alongside the push send). This in-memory
    // entry is just an optimistic placeholder so the user sees it instantly;
    // it gets replaced by the real, durable doc once the Firestore stream
    // in `_initStream()` picks it up.
  }

  /// Mark notification as read — updates both in-memory state and Firestore
  void markAsRead(String notificationId) {
    final updated = state.notifications.map((n) {
      if (n['id'] == notificationId) {
        return {...n, 'isRead': true};
      }
      return n;
    }).toList();

    final unread = updated.where((n) => !(n['isRead'] ?? n['is_read'] ?? false)).length;
    state = state.copyWith(notifications: updated, unreadCount: unread);

    // Persist read status to Firestore
    _updateReadStatusInFirestore(notificationId, true);
  }

  /// Mark all as read — updates both in-memory state and Firestore
  void markAllAsRead() {
    final unreadIds = state.notifications
        .where((n) => !(n['isRead'] ?? n['is_read'] ?? false))
        .map((n) => n['id']?.toString())
        .where((id) => id != null && id.isNotEmpty)
        .toList();

    final updated = state.notifications.map((n) {
      return {...n, 'isRead': true};
    }).toList();

    state = state.copyWith(
      notifications: updated,
      unreadCount: 0,
      hasNewNotification: false,
    );

    // Batch update Firestore
    _batchUpdateReadStatus(unreadIds.cast<String>());
  }

  /// Update read status for a single notification in Firestore
  Future<void> _updateReadStatusInFirestore(String notificationId, bool isRead) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .doc(notificationId)
          .update({'isRead': isRead});
    } catch (e) {
      debugPrint('NOTIFICATION_PROVIDER: Failed to update read status in Firestore: $e');
    }
  }

  /// Batch update read status for multiple notifications
  Future<void> _batchUpdateReadStatus(List<String> notificationIds) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || notificationIds.isEmpty) return;

      final batch = FirebaseFirestore.instance.batch();
      final collectionRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('notifications');

      for (final id in notificationIds) {
        batch.update(collectionRef.doc(id), {'isRead': true});
      }

      await batch.commit();
      debugPrint('NOTIFICATION_PROVIDER: Batch updated ${notificationIds.length} notifications as read');
    } catch (e) {
      debugPrint('NOTIFICATION_PROVIDER: Batch update read status failed: $e');
    }
  }

  /// Set error
  void setError(String error) {
    state = state.copyWith(error: error, isLoading: false);
  }

  /// Clear new notification flag
  void clearNewNotificationFlag() {
    state = state.copyWith(hasNewNotification: false);
  }

  /// Re-initialise the Firestore stream (used for pull-to-refresh)
  void reinitStream() {
    _initStream();
  }

  @override
  void dispose() {
    _notificationsSubscription?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }
}

/// Provider for notification notifier
final notificationNotifierProvider =
    StateNotifierProvider<NotificationNotifier, NotificationState>((ref) {
      return NotificationNotifier();
    });

/// Provider for unread notification count
final unreadCountProvider = Provider<int>((ref) {
  final state = ref.watch(notificationNotifierProvider);
  return state.unreadCount;
});

/// Provider for notifications list
final notificationsListProvider = Provider<List<Map<String, dynamic>>>((ref) {
  final state = ref.watch(notificationNotifierProvider);
  return state.notifications;
});

/// Provider for notification loading state
final notificationsLoadingProvider = Provider<bool>((ref) {
  final state = ref.watch(notificationNotifierProvider);
  return state.isLoading;
});

/// Provider to check if there are new notifications
final hasNewNotificationProvider = Provider<bool>((ref) {
  final state = ref.watch(notificationNotifierProvider);
  return state.hasNewNotification;
});
