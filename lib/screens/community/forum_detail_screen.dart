import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/forum_post_model.dart';
import '../../models/forum_comment_model.dart';
import '../../providers/forum_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_header.dart';
import '../../services/api_service.dart';
import '../auth/location_confirmation_screen.dart';
import 'package:timeago/timeago.dart' as timeago;

class ForumDetailScreen extends ConsumerStatefulWidget {
  final String postId;

  const ForumDetailScreen({super.key, required this.postId});

  @override
  ConsumerState<ForumDetailScreen> createState() => _ForumDetailScreenState();
}

class _ForumDetailScreenState extends ConsumerState<ForumDetailScreen> {
  final TextEditingController _commentController = TextEditingController();
  String? _replyingToId;
  String? _replyingToName;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _submitComment() {
    final body = _commentController.text.trim();
    if (body.isEmpty || _isSubmitting) return;

    final parentId = _replyingToId;

    // 1. Optimistic UI Updates Instantly
    _commentController.clear();
    setState(() {
      _replyingToId = null;
      _replyingToName = null;
    });

    // Create a local fake comment for instant feedback
    final user = ref.read(userModelProvider).value;
    final fakeComment = ForumComment(
      id: 'optimistic_${DateTime.now().millisecondsSinceEpoch}',
      postId: widget.postId,
      authorId: user?.uid ?? 'local_user',
      authorName: user?.name ?? 'You',
      authorProfilePicture: user?.profilePicture,
      authorKarma: user?.karmaPoints ?? 0,
      body: body,
      parentId: parentId,
      likeCount: 0,
      isLikedByMe: false,
      createdAt: DateTime.now(),
    );

    // Inject the comment into the feed and update counts
    ref.read(forumCommentsProvider(widget.postId).notifier).addCommentLocally(fakeComment);
    ref.read(forumPostDetailProvider(widget.postId).notifier).incrementCommentCountLocally();
    ref.invalidate(forumPostsProvider);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Comment posted locally! Syncing...')),
    );

    // 2. Background Network Request
    ApiService().createForumComment(
      postId: widget.postId,
      body: body,
      parentId: parentId,
    ).then((commentId) {
      if (commentId != null && mounted) {
        ref.read(forumCommentsProvider(widget.postId).notifier).loadComments();
      }
    }).catchError((e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to sync comment: $e')),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final postAsync = ref.watch(forumPostDetailProvider(widget.postId));
    final commentsAsync = ref.watch(forumCommentsProvider(widget.postId));

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppHeader(
        location: ref.watch(userAreaProvider) ?? "Your Location",
        showBackButton: true,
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
      body: postAsync.when(
        data: (post) => post == null 
          ? const Center(child: Text('Post not found')) 
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPostContent(post),
                        const Divider(thickness: 8, color: Color(0xFFF1F5F9)),
                        _buildCommentsHeader(post),
                        _buildCommentsList(commentsAsync),
                      ],
                    ),
                  ),
                ),
                _buildCommentInput(),
              ],
            ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  Widget _buildPostContent(ForumPost post) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundImage: post.authorProfilePicture != null 
                  ? NetworkImage(post.authorProfilePicture!) 
                  : null,
                child: post.authorProfilePicture == null ? const Icon(Icons.person) : null,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(post.authorName, style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('${post.authorKarma} Karma • ${timeago.format(post.createdAt)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(post.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text(post.body, style: const TextStyle(fontSize: 16, height: 1.6, color: Color(0xFF334155))),
          if (post.images.isNotEmpty) ...[
            const SizedBox(height: 16),
            ...post.images.map((img) => Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CachedNetworkImage(imageUrl: img, memCacheWidth: 800),
              ),
            )),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              _buildInteractionChip(
                icon: post.isLikedByMe ? Icons.favorite : Icons.favorite_border,
                label: post.likeCount.toString(),
                color: post.isLikedByMe ? Colors.red : const Color(0xFF64748B),
                onTap: () async {
                  final result = await ApiService().togglePostLike(post.id);
                  if (result != null) {
                    final updatedPost = ForumPost(
                      id: post.id,
                      authorId: post.authorId,
                      authorName: post.authorName,
                      authorProfilePicture: post.authorProfilePicture,
                      authorKarma: post.authorKarma,
                      category: post.category,
                      title: post.title,
                      body: post.body,
                      images: post.images,
                      city: post.city,
                      latitude: post.latitude,
                      longitude: post.longitude,
                      likeCount: result['likeCount'] ?? result['like_count'] ?? (post.isLikedByMe ? (post.likeCount > 0 ? post.likeCount - 1 : 0) : post.likeCount + 1),
                      commentCount: post.commentCount,
                      isLikedByMe: result['isLikedByMe'] ?? result['is_liked_by_me'] ?? !post.isLikedByMe,
                      createdAt: post.createdAt,
                      status: post.status,
                      itemTag: post.itemTag,
                      metadata: post.metadata,
                    );
                    ref.read(forumPostDetailProvider(widget.postId).notifier).updatePostLocally(updatedPost);
                    ref.read(forumPostsProvider.notifier).updatePostLocally(updatedPost);
                  }
                },
              ),
              const SizedBox(width: 16),
              _buildInteractionChip(
                icon: Icons.chat_bubble_outline,
                label: post.commentCount.toString(),
                color: const Color(0xFF64748B),
                onTap: () {},
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInteractionChip({required IconData icon, required String label, required Color color, required VoidCallback onTap}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: color.withOpacity(0.05), borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _buildCommentsHeader(ForumPost post) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Text('Comments (${post.commentCount})', 
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildCommentsList(AsyncValue<List<ForumComment>> commentsAsync) {
    return commentsAsync.when(
      data: (comments) => comments.isEmpty
        ? const Padding(
            padding: EdgeInsets.all(32.0),
            child: Center(child: Text('No comments yet. Start the conversation!')),
          )
        : ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: comments.length,
            itemBuilder: (context, index) => _buildCommentItem(comments[index]),
          ),
      loading: () => const Padding(
        padding: EdgeInsets.all(20.0),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(20.0),
        child: Text('Error loading comments: $e'),
      ),
    );
  }

  Widget _buildCommentItem(ForumComment comment, {bool isReply = false}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(isReply ? 50 : 16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundImage: comment.authorProfilePicture != null ? NetworkImage(comment.authorProfilePicture!) : null,
                child: comment.authorProfilePicture == null ? const Icon(Icons.person, size: 16) : null,
              ),
              const SizedBox(width: 8),
              Text(comment.authorName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(width: 8),
              Text(timeago.format(comment.createdAt), style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            ],
          ),
          const SizedBox(height: 4),
          Text(comment.body, style: const TextStyle(fontSize: 14, color: Color(0xFF334155))),
          const SizedBox(height: 4),
          Row(
            children: [
              GestureDetector(
                onTap: () async {
                  await ApiService().toggleCommentLike(widget.postId, comment.id);
                  // Refresh comments to show new like count/status
                  ref.read(forumCommentsProvider(widget.postId).notifier).loadComments();
                },
                child: Row(
                  children: [
                    Icon(comment.isLikedByMe ? Icons.favorite : Icons.favorite_border, size: 14, color: comment.isLikedByMe ? Colors.red : Colors.grey),
                    const SizedBox(width: 4),
                    Text(comment.likeCount.toString(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _replyingToId = comment.id;
                    _replyingToName = comment.authorName;
                  });
                },
                child: const Text('Reply', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
              ),
            ],
          ),
          // Sub-replies
          if (comment.replies.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...comment.replies.map((reply) => _buildCommentItem(reply, isReply: true)),
          ],
        ],
      ),
    );
  }

  Widget _buildCommentInput() {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + MediaQuery.of(context).viewInsets.bottom),
      decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4, offset: const Offset(0, -2))]),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_replyingToId != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: const Color(0xFFF1F5F9),
              child: Row(
                children: [
                  Text('Replying to $_replyingToName', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                  const Spacer(),
                  IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () => setState(() { _replyingToId = null; _replyingToName = null; })),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _commentController,
                  decoration: const InputDecoration(hintText: 'Add a comment...', border: InputBorder.none),
                  maxLines: null,
                ),
              ),
              IconButton(
                icon: _isSubmitting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send, color: Color(0xFF22C55E)),
                onPressed: _isSubmitting ? null : _submitComment,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
