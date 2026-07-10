import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/forum_post_model.dart';
import '../../providers/forum_provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:go_router/go_router.dart';
import '../../routes/app_router.dart';
import '../../services/api_service.dart';
import 'package:share_plus/share_plus.dart';

class ForumPostCard extends ConsumerWidget {
  final ForumPost post;
  final bool isDetail;

  const ForumPostCard({super.key, required this.post, this.isDetail = false});

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'success_stories':
        return const Color(0xFFF59E0B);
      case 'donation_help':
        return const Color(0xFF3B82F6);
      case 'general_chat':
        return const Color(0xFFA855F7);
      default:
        return const Color(0xFF337651);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDonation = post.itemTag == 'MARKETPLACE_DONATION';

    return GestureDetector(
      onTap: isDetail ? null : () {
        if (isDonation && post.metadata != null) {
          context.push(AppRouter.donationDetail, extra: post.metadata);
        } else {
          context.push('/community/post/${post.id}');
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                left: BorderSide(color: _getCategoryColor(post.category), width: 6),
              ),
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Author Info Row
                _buildAuthorRow(),
                
                const SizedBox(height: 12),
                
                // Post Title & Body
                Text(
                  post.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  post.body,
                  maxLines: isDetail ? null : 3,
                  overflow: isDetail ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.blueGrey.shade600,
                    height: 1.5,
                  ),
                ),
                
                if (post.images.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildImagesPreview(),
                ],
                
                const SizedBox(height: 16),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 12),
                
                // Interaction Row
                _buildInteractionRow(context, ref),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthorRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: const Color(0xFF1E4B33),
              backgroundImage: post.authorProfilePicture != null
                  ? NetworkImage(post.authorProfilePicture!)
                  : null,
              child: post.authorProfilePicture == null
                  ? Text(
                      post.authorName.isNotEmpty ? post.authorName[0].toUpperCase() : 'U',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                    )
                  : null,
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: const Icon(Icons.verified, color: Color(0xFF22C55E), size: 14),
              ),
            ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    post.authorName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.local_fire_department, color: Color(0xFFF59E0B), size: 12),
                        const SizedBox(width: 2),
                        Text(
                          '${post.authorKarma}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFF59E0B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  const Icon(Icons.access_time, size: 12, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    timeago.format(post.createdAt),
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _getCategoryColor(post.category).withOpacity(0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            post.category.split('_').map((e) => e.toUpperCase()).join(' '),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: _getCategoryColor(post.category),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildImagesPreview() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: CachedNetworkImage(
          imageUrl: post.images.first,
          fit: BoxFit.cover,
          memCacheWidth: 600,
          errorWidget: (context, error, stackTrace) => Container(
            color: Colors.grey.shade100,
            child: const Icon(Icons.image_not_supported, color: Colors.grey),
          ),
        ),
      ),
    );
  }

  Widget _buildInteractionRow(BuildContext context, WidgetRef ref) {
    if (post.itemTag == 'MARKETPLACE_DONATION') {
      return Row(
        children: [
          const Icon(Icons.info_outline, size: 16, color: Color(0xFF64748B)),
          const SizedBox(width: 8),
          const Text(
            'Tap to view donation details',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
          ),
          const Spacer(),
          TextButton(
            onPressed: () => context.push(AppRouter.donationDetail, extra: post.metadata),
            child: const Text('VIEW ITEM', style: TextStyle(color: Color(0xFF22C55E), fontWeight: FontWeight.bold)),
          ),
        ],
      );
    }

    return Row(
      children: [
        _buildActionButton(
          icon: post.isLikedByMe ? Icons.favorite : Icons.favorite_border,
          color: post.isLikedByMe ? Colors.red : const Color(0xFF94A3B8),
          label: post.likeCount.toString(),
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
              ref.read(forumPostsProvider.notifier).updatePostLocally(updatedPost);
            }
          },
        ),
        const SizedBox(width: 12),
        _buildActionButton(
          icon: Icons.chat_bubble_outline,
          color: const Color(0xFF94A3B8),
          label: post.commentCount.toString(),
          onTap: () => context.push('/community/post/${post.id}'),
        ),
        const SizedBox(width: 12),
        _buildActionButton(
          icon: Icons.share_outlined,
          color: const Color(0xFF94A3B8),
          label: null,
          onTap: () {
            final String textToShare = 'Hey! 👋 Check out this interesting post on the GiveLocally Community:\n\n'
                '✨ "${post.title}"\n'
                '💬 "${post.body}"\n\n'
                'What do you think? Join the discussion on the GiveLocally app! 🤝';
            Share.share(textToShare);
          },
        ),
        const Spacer(),
        _buildActionButton(
          icon: Icons.bookmark_border,
          color: const Color(0xFF94A3B8),
          label: null,
          onTap: () {}, // To be implemented
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color color,
    required String? label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: label == null ? 10 : 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            if (label != null) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
