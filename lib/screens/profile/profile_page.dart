import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/admin_provider.dart';
import 'package:givelocally_app/models/user_model.dart';

import '../../routes/app_router.dart';
import '../auth/profile_setup_screen.dart';
import 'privacy_settings_screen.dart';
import 'my_donations_screen.dart';
import 'received_items_screen.dart';

// Use indexed Firestore queries instead of downloading the full collection
final donationsCountStreamProvider = StreamProvider.family<int, String>((
  ref,
  userId,
) {
  return FirebaseFirestore.instance
      .collection('donations')
      .where('donorId', isEqualTo: userId)
      .snapshots()
      .map((s) => s.size);
});

final receivedCountStreamProvider = StreamProvider.family<int, String>((
  ref,
  userId,
) {
  return FirebaseFirestore.instance
      .collection('donations')
      .where('status', isEqualTo: 'completed')
      .where('claimed_by', isEqualTo: userId)
      .snapshots()
      .map((s) => s.size);
});

class ProfilePage extends ConsumerStatefulWidget {
  final bool showBackButton;
  const ProfilePage({super.key, this.showBackButton = true});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  String _getJoinedDate(UserModel? user) {
    if (user?.createdAt != null) {
      return DateFormat("MMM ''yy").format(user!.createdAt);
    }
    return "Jan '24";
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(profileProvider.notifier).loadProfile();
      if (kDebugMode) {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          debugPrint('CURRENT USER UID: ${user.uid}');
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(userModelProvider);
    final user = userAsync.value;
    final profileState = ref.watch(profileProvider);
    final userId = ref.watch(userIdProvider);

    // Watch real-time counts
    final donationsCountAsync = userId != null
        ? ref.watch(donationsCountStreamProvider(userId))
        : const AsyncValue.data(0);
    final receivedCountAsync = userId != null
        ? ref.watch(receivedCountStreamProvider(userId))
        : const AsyncValue.data(0);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: widget.showBackButton
            ? const BackButton(color: Colors.black)
            : null,
        title: const Text(
          "My Profile",
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
      ),
      body: profileState.isLoading && profileState.profile == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Column(
                children: [
                  _buildProfileHeader(user),
                  const SizedBox(height: 16),
                  _buildStatsGrid(user, profileState),
                  const SizedBox(height: 16),
                  _buildQuickStatsCard(
                    profileState,
                    0,
                    donationsCountAsync,
                    receivedCountAsync,
                  ),
                  const SizedBox(height: 16),
                  _buildBadgesSectionCard(),
                  const SizedBox(height: 16),
                  _buildAccountSettingsCard(),
                  const SizedBox(height: 16),
                  // Debug button - temporary
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/admin/debug'),
                      icon: const Icon(Icons.bug_report),
                      label: const Text('Debug Admin Access'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.blue,
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _buildProfileHeader(UserModel? user) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        children: [
          Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.green.shade100, width: 2),
                ),
                child: CircleAvatar(
                  radius: 55,
                  backgroundColor: Colors.grey.shade100,
                  backgroundImage:
                      user?.profilePicture != null &&
                          user!.profilePicture!.isNotEmpty
                      ? NetworkImage(user.profilePicture!)
                      : const NetworkImage('https://via.placeholder.com/150'),
                ),
              ),
              Positioned(
                bottom: 4,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Colors.black12, blurRadius: 6),
                    ],
                  ),
                  child: const Icon(
                    Icons.camera_alt,
                    size: 18,
                    color: Color(0xFF66BB6A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                user?.name ?? "User Name",
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A1C1E),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.verified, color: Color(0xFF66BB6A), size: 22),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            "${user?.area ?? 'Location'} • Joined ${_getJoinedDate(user)}",
            style: const TextStyle(color: Colors.grey, fontSize: 14),
          ),
          const SizedBox(height: 24),
          _buildEditButton(),
        ],
      ),
    );
  }

  Widget _buildEditButton() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const ProfileSetupScreen()),
          );
        },
        icon: const Icon(Icons.edit_outlined, size: 18, color: Colors.white),
        label: const Text(
          "Edit Profile",
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF66BB6A),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  Widget _buildStatsGrid(UserModel? user, ProfileState profileState) {
    final displayKarma =
        profileState.profile?.karmaPoints ?? user?.karmaPoints ?? 0;
    final rating =
        profileState.profile?.averageRating ?? user?.averageRating ?? 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _statCard("⭐ ${rating.toStringAsFixed(1)}", "RATING"),
          const SizedBox(width: 12),
          _statCard(
            "🌱 $displayKarma",
            "KARMA",
            iconColor: const Color(0xFF66BB6A),
          ),
        ],
      ),
    );
  }

  Widget _statCard(String val, String label, {Color? iconColor}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 15,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              val,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: iconColor ?? const Color(0xFF1A1C1E),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.grey,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickStatsCard(
    ProfileState profileState,
    int completionRate,
    AsyncValue<int> donationsAsync,
    AsyncValue<int> receivedAsync,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _quickStat(
            donationsAsync,
            "Donations",
            Icons.volunteer_activism_outlined,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const MyDonationsScreen(),
                ),
              );
            },
          ),
          _quickStat(
            receivedAsync,
            "Received",
            Icons.archive_outlined,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ReceivedItemsScreen(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _quickStat(
    AsyncValue<int> asyncVal,
    String label,
    IconData icon, {
    VoidCallback? onTap,
    String? customVal,
  }) {
    return InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, size: 24, color: Colors.blueGrey.shade300),
          const SizedBox(height: 10),
          asyncVal.when(
            data: (val) => Text(
              customVal ?? "$val",
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 17,
                color: Color(0xFF1A1C1E),
              ),
            ),
            loading: () => const SizedBox(
              height: 17,
              width: 17,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            error: (err, _) {
              debugPrint('STAT_ERROR ($label): $err');
              return const Text(
                "0",
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              );
            },
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: Colors.grey,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadgesSectionCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "BADGES",
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 13,
              letterSpacing: 0.8,
              color: Color(0xFF1A1C1E),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "New achievements are on the horizon! Adding the badges soon",
            style: TextStyle(color: Colors.blueGrey, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 24),
          Stack(
            alignment: Alignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _badgeItem("Top Giver", Icons.card_giftcard, Colors.orange),
                  _badgeItem("Verified", Icons.shield_outlined, Colors.blue),
                  _badgeItem("Speedy", Icons.flash_on, Colors.amber),
                ],
              ),
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                    child: Container(color: Colors.white.withOpacity(0.1)),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF66BB6A).withOpacity(0.9),
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Text(
                  "ARRIVING SHORTLY",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badgeItem(String label, IconData icon, Color color) {
    return Column(
      children: [
        Container(
          height: 60,
          width: 60,
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 28),
        ),
        const SizedBox(height: 10),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Color(0xFF4A4C4E),
          ),
        ),
      ],
    );
  }

  Widget _buildAccountSettingsCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "ACCOUNT & SETTINGS",
            style: TextStyle(
              color: Colors.grey,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 16),
          _settingsItem(
            Icons.history_rounded,
            "Transaction History",
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ReceivedItemsScreen(),
                ),
              );
            },
          ),
          _settingsItem(
            Icons.lock_rounded,
            "Privacy Settings",
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PrivacySettingsScreen(),
                ),
              );
            },
          ),
          _settingsItem(Icons.gavel_rounded, "Dispute Center", onTap: () {}),
          _settingsItem(Icons.payment_rounded, "Payment Methods", onTap: () {}),
          _buildNotificationSettingsItem(),
          // Admin section - only show if user is admin
          _buildAdminSection(),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(color: Color(0xFFF1F1F1)),
          ),
          InkWell(
            onTap: () async {
              await ref.read(authServiceProvider).signOut();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: const [
                  Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFD32F2F),
                    size: 24,
                  ),
                  SizedBox(width: 16),
                  Text(
                    "Log Out",
                    style: TextStyle(
                      color: Color(0xFFD32F2F),
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingsItem(IconData icon, String title, {VoidCallback? onTap}) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: const BoxDecoration(
            color: Color(0xFFF8F9FA),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 20, color: Colors.blueGrey.shade700),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1A1C1E),
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right,
          size: 20,
          color: Color(0xFFBDBDBD),
        ),
        onTap: onTap,
      );

  Widget _buildNotificationSettingsItem() {
    final unreadCount = ref.watch(unreadCountProvider);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: const BoxDecoration(
          color: Color(0xFFF8F9FA),
          shape: BoxShape.circle,
        ),
        child: Stack(
          children: [
            Icon(
              Icons.notifications_none_outlined,
              size: 20,
              color: Colors.blueGrey.shade700,
            ),
            if (unreadCount > 0)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  constraints: const BoxConstraints(minWidth: 8, minHeight: 8),
                ),
              ),
          ],
        ),
      ),
      title: const Text(
        "Notifications",
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1A1C1E),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (unreadCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$unreadCount unread',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.green.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right, size: 20, color: Color(0xFFBDBDBD)),
        ],
      ),
      onTap: () => context.push(AppRouter.notifications),
    );
  }

  Widget _buildAdminSection() {
    final isAdminAsync = ref.watch(isAdminProvider);

    // Debug logging
    isAdminAsync.when(
      data: (isAdmin) {
        debugPrint('Admin section check: isAdmin = $isAdmin');
      },
      loading: () {
        debugPrint('Admin section check: Loading...');
      },
      error: (err, _) {
        debugPrint('Admin section check: Error = $err');
      },
    );

    return isAdminAsync.when(
      data: (isAdmin) {
        if (!isAdmin) {
          debugPrint('Admin section: Not showing (user is not admin)');
          return const SizedBox.shrink();
        }

        debugPrint('Admin section: Showing admin dashboard option');
        return Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(color: Color(0xFFF1F1F1)),
            ),
            _settingsItem(
              Icons.admin_panel_settings,
              'Admin Dashboard',
              onTap: () => context.push(AppRouter.adminDashboard),
            ),
            Consumer(
              builder: (context, ref, _) {
                final pendingCountAsync = ref.watch(
                  pendingBloodRequestsCountProvider,
                );
                return pendingCountAsync.when(
                  data: (count) {
                    if (count == 0) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(left: 56, bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 8,
                                  color: Colors.red.shade600,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '$count pending',
                                  style: TextStyle(
                                    color: Colors.red.shade700,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                );
              },
            ),
          ],
        );
      },
      loading: () {
        debugPrint('Admin section: Still loading...');
        return const SizedBox.shrink();
      },
      error: (err, _) {
        debugPrint('Admin section error: $err');
        return const SizedBox.shrink();
      },
    );
  }
}
