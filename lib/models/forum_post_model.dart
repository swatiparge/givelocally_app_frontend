import 'package:cloud_firestore/cloud_firestore.dart';

class ForumPost {
  final String id;
  final String authorId;
  final String authorName;
  final String? authorProfilePicture;
  final int authorKarma;
  final String category;
  final String title;
  final String body;
  final List<String> images;
  final String city;
  final double? latitude;
  final double? longitude;
  final int likeCount;
  final int commentCount;
  final bool isLikedByMe;
  final DateTime createdAt;
  final String status;
  final String? itemTag; // e.g., 'RECEIVED' or 'DONATED'
  final bool isMarketplaceItem;
  final Map<String, dynamic>? metadata; // Original data for marketplace items

  ForumPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorProfilePicture,
    this.authorKarma = 0,
    required this.category,
    required this.title,
    required this.body,
    this.images = const [],
    required this.city,
    this.latitude,
    this.longitude,
    this.likeCount = 0,
    this.commentCount = 0,
    this.isLikedByMe = false,
    required this.createdAt,
    this.status = 'active',
    this.itemTag,
    this.isMarketplaceItem = false,
    this.metadata,
  });

  factory ForumPost.fromMap(Map<String, dynamic> map) {
    // Robust timestamp parser — handles all backend formats:
    // • Firestore Timestamp (direct SDK)
    // • {_seconds, _nanoseconds} map (HTTP Cloud Functions)
    // • ISO 8601 string
    // • Unix epoch int (milliseconds)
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

    return ForumPost(
      id: map['id']?.toString() ?? '',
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
      category: map['category']?.toString() ?? 'general',
      title: map['title']?.toString() ?? '',
      body: map['body']?.toString() ?? '',
      images: List<String>.from(map['images'] ?? []),
      city: map['city']?.toString() ?? '',
      latitude: (map['latitude'] ?? map['lat'])?.toDouble(),
      longitude: (map['longitude'] ?? map['lng'] ?? map['lon'])?.toDouble(),
      likeCount: (map['likeCount'] ?? map['like_count'] ?? map['likes'] ?? 0) as int,
      commentCount: (map['commentCount'] ?? map['comment_count'] ?? map['comments'] ?? 0) as int,
      isLikedByMe: (map['isLikedByMe'] ?? map['is_liked_by_me'] ?? false) as bool,
      createdAt: parseDate(map['createdAt'] ?? map['created_at'] ?? map['postedAt'] ?? map['posted_at'] ?? map['timestamp']),
      status: map['status']?.toString() ?? 'active',
      itemTag: map['itemTag']?.toString() ?? map['item_tag']?.toString(),
      isMarketplaceItem: (map['isMarketplaceItem'] ?? map['is_marketplace_item'] ?? false) as bool,
      metadata: map['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'authorId': authorId,
      'authorName': authorName,
      'category': category,
      'title': title,
      'body': body,
      'images': images,
      'city': city,
      'latitude': latitude,
      'longitude': longitude,
      'itemTag': itemTag,
    };
  }
}
