import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/forum_post_model.dart';
import '../../providers/forum_provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:go_router/go_router.dart';
import '../../routes/app_router.dart';
import '../../services/api_service.dart';

class ForumPostCard extends ConsumerWidget {
  final ForumPost post;

  const ForumPostCard({super.key, required this.post});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDonation = post.itemTag == 'MARKETPLACE_DONATION';

    return GestureDetector(
      onTap: () {
        if (isDonation && post.metadata != null) {
          context.push(AppRouter.donationDetail, extra: post.metadata);
        } else {
          context.push('/community/post/${post.id}');
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade100, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Author Info Row
            _buildAuthorRow(),
            
            const SizedBox(height: 12),
            
            // Post Category Chip
            _buildCategoryChip(),
            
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
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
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
            const Divider(height: 1),
            const SizedBox(height: 12),
            
            // Interaction Row
            _buildInteractionRow(context, ref),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthorRow() {
    return Row(
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: Colors.grey.shade200,
          backgroundImage: post.authorProfilePicture != null
              ? NetworkImage(post.authorProfilePicture!)
              : null,
          child: post.authorProfilePicture == null
              ? const Icon(Icons.person, color: Colors.grey)
              : null,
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
                      fontSize: 15,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  if (post.itemTag == 'MARKETPLACE_DONATION') ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'NEW DONATION',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF22C55E),
                        ),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.stars, color: Color(0xFFF59E0B), size: 12),
                          const SizedBox(width: 4),
                          Text(
                            '${post.authorKarma}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                timeago.format(post.createdAt),
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryChip() {
    String label = post.category.split('_').map((word) {
      if (word.isEmpty) return '';
      return word[0].toUpperCase() + word.substring(1);
    }).join(' ');
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Color(0xFF475569),
        ),
      ),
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
          color: post.isLikedByMe ? Colors.red : const Color(0xFF64748B),
          label: post.likeCount.toString(),
          onTap: () async {
            final result = await ApiService().togglePostLike(post.id);
            if (result != null) {
              // updated count from result
              // We should update locally for snappy UI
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
        const SizedBox(width: 24),
        _buildActionButton(
          icon: Icons.chat_bubble_outline,
          color: const Color(0xFF64748B),
          label: post.commentCount.toString(),
          onTap: () => context.push('/community/post/${post.id}'),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
