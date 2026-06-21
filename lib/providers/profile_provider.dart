import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import 'package:givelocally_app/models/user_model.dart';

class ProfileState {
  final UserModel? profile;
  final bool isLoading;
  final String? error;
  final Map<String, dynamic>? privacySettings;
  final int completionRate;
  final int totalDonations;
  final int totalReceived;

  ProfileState({
    this.profile,
    this.isLoading = false,
    this.error,
    this.privacySettings,
    this.completionRate = 0,
    this.totalDonations = 0,
    this.totalReceived = 0,
  });

  ProfileState copyWith({
    UserModel? profile,
    bool? isLoading,
    String? error,
    Map<String, dynamic>? privacySettings,
    int? completionRate,
    int? totalDonations,
    int? totalReceived,
  }) {
    return ProfileState(
      profile: profile ?? this.profile,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      privacySettings: privacySettings ?? this.privacySettings,
      completionRate: completionRate ?? this.completionRate,
      totalDonations: totalDonations ?? this.totalDonations,
      totalReceived: totalReceived ?? this.totalReceived,
    );
  }
}

class ProfileNotifier extends StateNotifier<ProfileState> {
  final Ref _ref;
  final ApiService _apiService = ApiService();

  ProfileNotifier(this._ref) : super(ProfileState()) {
    loadProfile();
  }

  Future<void> loadProfile() async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      // Force refresh ID token to get latest data
      final profileData = await _apiService.getMyProfile();

      if (profileData != null) {
        // Log the exact keys received from backend to diagnose 0 counts
        debugPrint('PROFILE_DEBUG: Raw Data Keys: ${profileData.keys.toList()}');
        debugPrint('PROFILE_DEBUG: total_donations=${profileData['total_donations']}, total_received=${profileData['total_received']}');
        
        final userModel = _mapToUserModel(profileData);
        
        // Handle different field naming conventions from backend
        final int donations = profileData['total_donations'] ?? profileData['donations_count'] ?? 0;
        final int received = profileData['total_received'] ?? profileData['received_count'] ?? 0;
        final int rate = profileData['completion_rate'] ?? profileData['success_rate'] ?? 0;

        state = state.copyWith(
          profile: userModel,
          isLoading: false,
          privacySettings: {
            'phone_visible': profileData['phone_visible'] ?? false,
            'email_visible': profileData['email_visible'] ?? false,
            'picture_visible': profileData['picture_visible'] ?? true,
          },
          completionRate: rate,
          totalDonations: donations,
          totalReceived: received,
        );
      } else {
        state = state.copyWith(isLoading: false);
      }
    } catch (e) {
      debugPrint('PROFILE_PROVIDER: loadProfile ERROR: $e');
      state = state.copyWith(
        isLoading: false,
        error: 'Failed to load profile: $e',
      );
    }
  }

  Future<bool> updateProfile({
    String? name,
    String? email,
    String? bloodGroup,
    String? bio,
    String? profilePicture,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      final success = await _apiService.updateUserProfile(
        name: name,
        email: email,
        bloodGroup: bloodGroup,
        bio: bio,
        profilePicture: profilePicture,
      );

      if (success) {
        await loadProfile();
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          error: 'Failed to update profile',
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Error updating profile: $e',
      );
      return false;
    }
  }

  Future<bool> updatePrivacy({
    bool? phoneVisible,
    bool? emailVisible,
    bool? pictureVisible,
  }) async {
    try {
      final success = await _apiService.updatePrivacySettings(
        phoneVisible: phoneVisible,
        emailVisible: emailVisible,
        pictureVisible: pictureVisible,
      );

      if (success) {
        final newSettings = Map<String, dynamic>.from(
          state.privacySettings ?? {},
        );
        if (phoneVisible != null) newSettings['phone_visible'] = phoneVisible;
        if (emailVisible != null) newSettings['email_visible'] = emailVisible;
        if (pictureVisible != null)
          newSettings['picture_visible'] = pictureVisible;

        state = state.copyWith(privacySettings: newSettings);
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('ProfileProvider: updatePrivacy ERROR: $e');
      return false;
    }
  }

  UserModel _mapToUserModel(Map<String, dynamic> data) {
    return UserModel(
      uid: data['uid'] ?? '',
      phone: data['phone'] ?? data['full_phone'] ?? '',
      name: data['name'],
      email: data['email'] ?? data['full_email'],
      bloodGroup: data['bloodGroup'],
      profilePicture: data['profilePicture'],
      bio: data['bio'],
      address: data['address'],
      area: data['area'],
      karmaPoints: data['karma_points'] ?? 0,
      badges: List<String>.from(data['badges'] ?? []),
      trustScore: data['trust_score'] ?? 50,
      totalDonations: data['total_donations'] ?? data['donations_count'] ?? 0,
      totalReceived: data['total_received'] ?? data['received_count'] ?? 0,
      averageRating: (data['average_rating'] ?? 0.0).toDouble(),
      createdAt: DateTime.now(), // Fallback
      lastActive: DateTime.now(),
      phoneVisible: data['phone_visible'] ?? false,
      emailVisible: data['email_visible'] ?? false,
      profilePicVisible: data['picture_visible'] ?? true,
    );
  }

  void clearError() {
    state = state.copyWith(error: null);
  }
}

final profileProvider = StateNotifierProvider<ProfileNotifier, ProfileState>((
  ref,
) {
  return ProfileNotifier(ref);
});

final profileLoadingProvider = Provider<bool>((ref) {
  return ref.watch(profileProvider).isLoading;
});

final profileErrorProvider = Provider<String?>((ref) {
  return ref.watch(profileProvider).error;
});

final privacySettingsProvider = Provider<Map<String, dynamic>?>((ref) {
  return ref.watch(profileProvider).privacySettings;
});

final completionRateProvider = Provider<int>((ref) {
  return ref.watch(profileProvider).completionRate;
});
