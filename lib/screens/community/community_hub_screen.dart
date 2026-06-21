import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../widgets/app_header.dart';
import '../../providers/auth_provider.dart';
import '../auth/location_confirmation_screen.dart';
import 'tabs/forum_list_tab.dart';
import 'tabs/events_list_tab.dart';

class CommunityHubScreen extends ConsumerStatefulWidget {
  const CommunityHubScreen({super.key});

  @override
  ConsumerState<CommunityHubScreen> createState() => _CommunityHubScreenState();
}

class _CommunityHubScreenState extends ConsumerState<CommunityHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userArea = ref.watch(userAreaProvider);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppHeader(
        location: userArea ?? "Your Location",
        onMenuTap: () => Scaffold.of(context).openEndDrawer(),
        onLocationTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const LocationConfirmationScreen(
                navigateToProfileSetup: false,
              ),
            ),
          ).then((_) {
            ref.invalidate(userModelProvider);
          });
        },
      ),
      body: Column(
        children: [
          // Tabs
          // Custom TabBar (matches stitch-like design)
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Colors.grey.shade200, width: 1),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF22C55E), // Green indicator
              indicatorWeight: 3,
              labelColor: const Color(0xFF1E293B),
              unselectedLabelColor: const Color(0xFF94A3B8),
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              tabs: const [
                Tab(text: 'Discussions'),
                Tab(text: 'Events'),
              ],
            ),
          ),

          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                const ForumListTab(),
                _buildEventsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

   Widget _buildEventsTab() {
    return const EventsListTab();
  }
}
