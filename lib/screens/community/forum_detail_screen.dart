import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/forum_post_model.dart';
import '../../models/forum_comment_model.dart';
import '../../providers/forum_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_header.dart';
import '../../widgets/community/forum_post_card.dart';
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

    _commentController.clear();
    setState(() {
      _replyingToId = null;
      _replyingToName = null;
    });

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

    ref.read(forumCommentsProvider(widget.postId).notifier).addCommentLocally(fakeComment);
    ref.read(forumPostDetailProvider(widget.postId).notifier).incrementCommentCountLocally();
    ref.invalidate(forumPostsProvider);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Comment posted!')),
    );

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
      backgroundColor: const Color(0xFFF6F8F6),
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
                        ForumPostCard(post: post, isDetail: true),
                        _buildCommentsHeader(post),
                        _buildCommentsList(commentsAsync),
                        const SizedBox(height: 20),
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

  Widget _buildCommentsHeader(ForumPost post) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Row(
        children: [
          const Text('Comments', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: const BoxDecoration(color: Color(0xFF1E4B33), shape: BoxShape.circle),
            child: Text('${post.commentCount}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 16),
          Expanded(child: Divider(color: Colors.grey.shade300, thickness: 1.5)),
        ],
      ),
    );
  }

  Widget _buildCommentsList(AsyncValue<List<ForumComment>> commentsAsync) {
    return commentsAsync.when(
      data: (comments) => comments.isEmpty
        ? const Padding(
            padding: EdgeInsets.all(32.0),
            child: Center(child: Text('No comments yet. Start the conversation!', style: TextStyle(color: Color(0xFF64748B)))),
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
    return Container(
      margin: EdgeInsets.fromLTRB(isReply ? 48 : 16, 8, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: const Color(0xFFB91C1C),
                backgroundImage: comment.authorProfilePicture != null ? NetworkImage(comment.authorProfilePicture!) : null,
                child: comment.authorProfilePicture == null ? Text(comment.authorName.isNotEmpty ? comment.authorName[0].toUpperCase() : 'U', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)) : null,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(comment.authorName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF1E293B))),
                  Row(
                    children: [
                      const Icon(Icons.access_time, size: 10, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(timeago.format(comment.createdAt), style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(comment.body, style: const TextStyle(fontSize: 14, color: Color(0xFF475569), height: 1.5)),
          const SizedBox(height: 12),
          Row(
            children: [
              GestureDetector(
                onTap: () async {
                  await ApiService().toggleCommentLike(widget.postId, comment.id);
                  ref.read(forumCommentsProvider(widget.postId).notifier).loadComments();
                },
                child: Row(
                  children: [
                    Icon(comment.isLikedByMe ? Icons.favorite : Icons.favorite_border, size: 14, color: comment.isLikedByMe ? Colors.red : Colors.grey),
                    const SizedBox(width: 4),
                    Text(comment.likeCount.toString(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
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
          if (comment.replies.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...comment.replies.map((reply) => _buildCommentItem(reply, isReply: true)),
          ],
        ],
      ),
    );
  }

  Widget _buildCommentInput() {
    final user = ref.read(userModelProvider).value;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).viewInsets.bottom),
      decoration: BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Colors.grey.shade200))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_replyingToId != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
              child: Row(
                children: [
                  Text('Replying to $_replyingToName', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => setState(() { _replyingToId = null; _replyingToName = null; }),
                    child: const Icon(Icons.close, size: 16, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: const Color(0xFF1E4B33),
                child: Text(user?.name?.isNotEmpty == true ? user!.name![0].toUpperCase() : 'U', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _commentController,
                  decoration: InputDecoration(
                    hintText: 'Add a comment...',
                    hintStyle: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w600),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    suffixIcon: const Icon(Icons.sentiment_satisfied_alt, color: Colors.grey),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: Color(0xFFD1E5D5), width: 1.5)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: Color(0xFF22C55E), width: 1.5)),
                  ),
                  maxLines: null,
                ),
              ),
              const SizedBox(width: 12),
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFFE6F4EA),
                child: IconButton(
                  icon: _isSubmitting 
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF22C55E))) 
                    : const Icon(Icons.send_outlined, color: Color(0xFF22C55E), size: 18),
                  onPressed: _isSubmitting ? null : _submitComment,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
