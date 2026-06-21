// lib/providers/auth_provider.dart
// Riverpod State Management for Authentication
// Phase 5: State Management Migration

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import 'package:givelocally_app/models/user_model.dart';

/// Provider for AuthService instance
///
/// This provider gives access to the AuthService singleton
/// during the migration period from Provider to Riverpod
final authServiceProvider = ChangeNotifierProvider<AuthService>((ref) {
  return AuthService();
});

/// Provider for current Firebase User
///
/// Returns null if not logged in, User if authenticated
/// Automatically updates when auth state changes
final firebaseUserProvider = StreamProvider<User?>((ref) {
  final authService = ref.watch(authServiceProvider);
  return authService.user;
});

/// Provider for authentication state
///
/// Use this to check if user is logged in
final isAuthenticatedProvider = Provider<bool>((ref) {
  final userAsync = ref.watch(firebaseUserProvider);
  return userAsync.when(
    data: (user) => user != null,
    loading: () => false,
    error: (err, stack) => false,
  );
});

/// Provider for current user model from Firestore
///
/// Returns null if not logged in or user data not loaded
final userModelProvider = Provider<AsyncValue<UserModel?>>((ref) {
  final authService = ref.watch(authServiceProvider);
  return AsyncValue.data(authService.userModel);
});

// Provider for user loading state
final userLoadingProvider = Provider<bool>((ref) {
  final auth = ref.watch(authServiceProvider);
  return auth.isLoading;
});

/// Provider for user ID
final userIdProvider = Provider<String?>((ref) {
  final auth = ref.watch(authServiceProvider);
  return auth.firebaseUser?.uid;
});

/// Provider for user phone number
final userPhoneProvider = Provider<String?>((ref) {
  final userAsync = ref.watch(firebaseUserProvider);
  return userAsync.when(
    data: (user) => user?.phoneNumber,
    loading: () => null,
    error: (_, __) => null,
  );
});

/// Provider for user karma points
final userKarmaProvider = Provider<int>((ref) {
  final user = ref.watch(userModelProvider).value;
  return user?.karmaPoints ?? 0;
});

/// Provider for user profile picture
final userProfilePictureProvider = Provider<String?>((ref) {
  final user = ref.watch(userModelProvider).value;
  return user?.profilePicture;
});

/// Provider for user name
final userNameProvider = Provider<String?>((ref) {
  final user = ref.watch(userModelProvider).value;
  return user?.name;
});

/// Provider for user area/location
final userAreaProvider = Provider<String?>((ref) {
  final user = ref.watch(userModelProvider).value;
  return user?.area;
});

/// Provider for user trust score
final userTrustScoreProvider = Provider<int>((ref) {
  final user = ref.watch(userModelProvider).value;
  return user?.trustScore ?? 50;
});

/// Provider for user badges
final userBadgesProvider = Provider<List<String>>((ref) {
  final user = ref.watch(userModelProvider).value;
  return user?.badges ?? [];
});

/// Provider to check if user is banned
final isUserBannedProvider = Provider<bool>((ref) {
  final user = ref.watch(userModelProvider).value;
  return user?.isBanned ?? false;
});

/// StateNotifier for Auth Operations
///
/// Use this for operations that need loading states and error handling
class AuthNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;

  AuthNotifier(this._ref) : super(const AsyncValue.data(null));

  Future<void> signOut() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final authService = _ref.read(authServiceProvider);
      await authService.signOut();
    });
  }

  Future<void> refreshUserData() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      // Force refresh of user data
      _ref.invalidate(userModelProvider);
    });
  }
}

/// Provider for AuthNotifier
final authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AsyncValue<void>>((ref) {
      return AuthNotifier(ref);
    });

/// Migration Notes:
///
/// OLD (Provider):
/// ```dart
/// final authService = Provider.of<AuthService>(context);
/// final user = authService.userModel;
/// ```
///
/// NEW (Riverpod):
/// ```dart
/// final userAsync = ref.watch(userModelProvider);
/// userAsync.when(
///   data: (user) => Text(user?.name ?? 'Guest'),
///   loading: () => CircularProgressIndicator(),
///   error: (err, stack) => Text('Error: $err'),
/// );
/// ```
///
/// Or use ConsumerWidget:
/// ```dart
/// class MyWidget extends ConsumerWidget {
///   @override
///   Widget build(BuildContext context, WidgetRef ref) {
///     final userName = ref.watch(userNameProvider);
///     return Text(userName ?? 'Guest');
///   }
/// }
/// ```
