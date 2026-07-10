import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/forum_provider.dart';
import '../../../widgets/community/forum_post_card.dart';
import 'package:go_router/go_router.dart';

class ForumListTab extends ConsumerStatefulWidget {
  const ForumListTab({super.key});

  @override
  ConsumerState<ForumListTab> createState() => _ForumListTabState();
}

class _ForumListTabState extends ConsumerState<ForumListTab> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      ref.read(forumPostsProvider.notifier).loadPosts();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(forumPostsProvider);
    final selectedCategory = ref.watch(forumCategoryProvider);

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: RefreshIndicator(
        onRefresh: () => ref.read(forumPostsProvider.notifier).loadPosts(isRefresh: true),
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Category Selector
            SliverToBoxAdapter(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      _buildCategoryChip('All', 'all', selectedCategory, const Color(0xFF337651)),
                      _buildCategoryChip('Success Stories', 'success_stories', selectedCategory, const Color(0xFFF59E0B)),
                      _buildCategoryChip('Donation Help', 'donation_help', selectedCategory, const Color(0xFF3B82F6)),
                      _buildCategoryChip('General Chat', 'general_chat', selectedCategory, const Color(0xFFA855F7)),
                    ],
                  ),
                ),
              ),
            ),

            // Error State
            if (state.error != null && state.posts.isEmpty)
              SliverFillRemaining(
                child: _buildErrorState(state.error!),
              )
            // Empty State
            else if (state.posts.isEmpty && !state.isLoading)
              SliverFillRemaining(
                child: _buildEmptyState(),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    if (index < state.posts.length) {
                      return ForumPostCard(post: state.posts[index]);
                    } else if (state.hasMore) {
                      return const Padding(
                        padding: EdgeInsets.all(32.0),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    } else {
                      return const SizedBox(height: 80); // Bottom padding
                    }
                  },
                  childCount: state.posts.length + (state.hasMore ? 1 : 1),
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'create_forum_post',
        onPressed: () => context.push('/community/create'),
        backgroundColor: const Color(0xFF1E4B33),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: const Icon(Icons.edit_outlined, color: Colors.white),
      ),
    );
  }

  Widget _buildCategoryChip(String label, String value, String selectedValue, Color color) {
    final isSelected = value == selectedValue;
    return GestureDetector(
      onTap: () {
        ref.read(forumCategoryProvider.notifier).state = value;
      },
      child: Container(
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isSelected ? color : color.withOpacity(0.5),
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : color,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off_rounded, size: 64, color: Colors.red.shade300),
            const SizedBox(height: 16),
            const Text(
              'Connection Error',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
            ),
            const SizedBox(height: 8),
            Text(
              'We had trouble connecting to the community feed. Please check your internet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => ref.read(forumPostsProvider.notifier).loadPosts(isRefresh: true),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF22C55E),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.forum_outlined, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          const Text(
            'No discussions yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 8),
          const Text(
            'Be the first to start a conversation\nin your city!',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF94A3B8)),
          ),
        ],
      ),
    );
  }
}
