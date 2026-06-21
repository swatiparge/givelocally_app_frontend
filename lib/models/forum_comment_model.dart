import 'package:cloud_firestore/cloud_firestore.dart';

class ForumComment {
  final String id;
  final String postId;
  final String authorId;
  final String authorName;
  final String? authorProfilePicture;
  final int authorKarma;
  final String body;
  final String? parentId; // Used for replies
  final int likeCount;
  final bool isLikedByMe;
  final DateTime createdAt;
  final List<ForumComment> replies;

  ForumComment({
    required this.id,
    required this.postId,
    required this.authorId,
    required this.authorName,
    this.authorProfilePicture,
    this.authorKarma = 0,
    required this.body,
    this.parentId,
    this.likeCount = 0,
    this.isLikedByMe = false,
    required this.createdAt,
    this.replies = const [],
  });

  factory ForumComment.fromMap(Map<String, dynamic> map) {
    DateTime parseDate(dynamic val) {
      if (val == null) return DateTime.now();
      if (val is Timestamp) return val.toDate();
      if (val is Map) {
        final secs = val['_seconds'] ?? val['seconds'];
        if (secs != null) {
          return DateTime.fromMillisecondsSinceEpoch((secs as num).toInt() * 1000);
        }
      }
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    return ForumComment(
      id: map['id']?.toString() ?? '',
      postId: map['postId']?.toString() ?? map['post_id']?.toString() ?? '',
      authorId: map['authorId']?.toString() ?? map['author_id']?.toString() ?? '',
      authorName: map['authorName']?.toString() ?? 
                 map['author_name']?.toString() ?? 
                 map['userName']?.toString() ?? 
                 map['user_name']?.toString() ?? 
                 map['name']?.toString() ??
                 map['displayName']?.toString() ??
                 map['display_name']?.toString() ??
                 'Anonymous',
      authorProfilePicture: map['authorProfilePicture']?.toString() ?? 
                           map['author_photo']?.toString() ?? 
                           map['author_profile_picture']?.toString(),
      authorKarma: (map['authorKarma'] ?? map['author_karma'] ?? 0) as int,
      body: map['body']?.toString() ?? '',
      parentId: map['parent_id']?.toString() ?? map['parentId']?.toString(),
      likeCount: (map['likeCount'] ?? map['like_count'] ?? map['likes'] ?? 0) as int,
      isLikedByMe: (map['isLikedByMe'] ?? map['is_liked_by_me'] ?? false) as bool,
      createdAt: parseDate(map['createdAt'] ?? map['created_at'] ?? map['timestamp']),
      replies: (map['replies'] as List?)
              ?.map((r) => ForumComment.fromMap(r as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}
