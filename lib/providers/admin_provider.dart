// lib/providers/admin_provider.dart
// Admin state management and authentication check

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Provider for admin state
final adminProvider = StateNotifierProvider<AdminNotifier, AdminState>((ref) {
  return AdminNotifier();
});

/// Provider to check admin status — only re-fetches when the user UID changes
final isAdminProvider = StreamProvider<bool>((ref) {
  final auth = FirebaseAuth.instance;
  String? _lastCheckedUid;
  bool _lastResult = false;

  return auth.authStateChanges().asyncMap((user) async {
    if (user == null) {
      _lastCheckedUid = null;
      _lastResult = false;
      return false;
    }
    // UID unchanged (token refresh etc.) — skip Firestore round-trip
    if (_lastCheckedUid == user.uid) {
      return _lastResult;
    }
    _lastCheckedUid = user.uid;

    try {
      final adminDoc = await FirebaseFirestore.instance
          .collection('admins')
          .doc(user.uid)
          .get();
      _lastResult = adminDoc.exists;
      return _lastResult;
    } catch (e) {
      debugPrint('Error checking admin status: $e');
      return false;
    }
  });
});

/// Provider for pending blood requests count
final pendingBloodRequestsCountProvider = StreamProvider<int>((ref) {
  return FirebaseFirestore.instance
      .collection('donations')
      .where('category', isEqualTo: 'blood')
      .where('verification_status', isEqualTo: 'pending')
      .snapshots()
      .map((snapshot) => snapshot.docs.length);
});

/// Admin state model
class AdminState {
  final bool isAdmin;
  final bool isLoading;
  final int pendingCount;
  final int approvedToday;
  final int rejectedToday;
  final String? error;

  AdminState({
    this.isAdmin = false,
    this.isLoading = true,
    this.pendingCount = 0,
    this.approvedToday = 0,
    this.rejectedToday = 0,
    this.error,
  });

  AdminState copyWith({
    bool? isAdmin,
    bool? isLoading,
    int? pendingCount,
    int? approvedToday,
    int? rejectedToday,
    String? error,
  }) {
    return AdminState(
      isAdmin: isAdmin ?? this.isAdmin,
      isLoading: isLoading ?? this.isLoading,
      pendingCount: pendingCount ?? this.pendingCount,
      approvedToday: approvedToday ?? this.approvedToday,
      rejectedToday: rejectedToday ?? this.rejectedToday,
      error: error ?? this.error,
    );
  }
}

/// Admin notifier
class AdminNotifier extends StateNotifier<AdminState> {
  AdminNotifier() : super(AdminState()) {
    _init();
  }

  Future<void> _init() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      state = AdminState(isAdmin: false, isLoading: false);
      return;
    }

    try {
      // Check if user is admin
      final adminDoc = await FirebaseFirestore.instance
          .collection('admins')
          .doc(user.uid)
          .get();

      final isAdmin = adminDoc.exists;
      state = state.copyWith(isAdmin: isAdmin, isLoading: false);

      if (isAdmin) {
        // Load initial stats
        await _loadStats();
      }
    } catch (e) {
      state = state.copyWith(
        isAdmin: false,
        isLoading: false,
        error: 'Failed to check admin status: $e',
      );
    }
  }

  Future<void> _loadStats() async {
    try {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);

      // Today's approvals
      final approvedSnapshot = await FirebaseFirestore.instance
          .collection('donations')
          .where('category', isEqualTo: 'blood')
          .where('verification_status', isEqualTo: 'approved')
          .where(
            'verified_at',
            isGreaterThanOrEqualTo: Timestamp.fromDate(todayStart),
          )
          .count()
          .get();

      // Today's rejections
      final rejectedSnapshot = await FirebaseFirestore.instance
          .collection('donations')
          .where('category', isEqualTo: 'blood')
          .where('verification_status', isEqualTo: 'rejected')
          .where(
            'verified_at',
            isGreaterThanOrEqualTo: Timestamp.fromDate(todayStart),
          )
          .count()
          .get();

      // Pending count
      final pendingSnapshot = await FirebaseFirestore.instance
          .collection('donations')
          .where('category', isEqualTo: 'blood')
          .where('verification_status', isEqualTo: 'pending')
          .count()
          .get();

      state = state.copyWith(
        approvedToday: approvedSnapshot.count ?? 0,
        rejectedToday: rejectedSnapshot.count ?? 0,
        pendingCount: pendingSnapshot.count ?? 0,
      );
    } catch (e) {
      debugPrint('Error loading admin stats: $e');
      // If statistics fail to load, we still want to show the dashboard
      // but we should log the error to the state if it's a critical one like missing index
      if (e.toString().contains('requires an index')) {
        state = state.copyWith(error: 'The database requires an index to load statistics. Please check the backend configuration.');
        
        // Explicitly print the index link if it's a FirebaseException
        if (e is FirebaseException) {
          debugPrint('***************************************************');
          debugPrint('🔗 CLOUD FIRESTORE INDEX REQUIRED 🔗');
          debugPrint('A query in AdminProvider requires a composite index.');
          debugPrint('Click this link to create it:');
          debugPrint('${e.code}: ${e.message}');
          debugPrint('***************************************************');
        }
      }
    }
  }

  void refresh() {
    if (state.isAdmin) {
      _loadStats();
    }
  }
}
