import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/forum_post_model.dart';
import '../models/forum_comment_model.dart';
import '../services/api_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'auth_provider.dart';

// --- Category Selection ---
final forumCategoryProvider = StateProvider<String>((ref) => 'all');

/// Provider for the normalized city name used for forum filtering
final normalizedCityProvider = Provider<String>((ref) {
  final user = ref.watch(userModelProvider).value;
  String rawCity = user?.area ?? user?.address ?? 'unknown';
  return rawCity.trim().toLowerCase();
});

// --- Forum Posts List (Paginated) ---
class ForumPostsState {
  final List<ForumPost> posts;
  final bool isLoading;
  final bool hasMore;
  final String? error;

  ForumPostsState({
    this.posts = const [],
    this.isLoading = false,
    this.hasMore = true,
    this.error,
  });

  ForumPostsState copyWith({
    List<ForumPost>? posts,
    bool? isLoading,
    bool? hasMore,
    String? error,
  }) {
    return ForumPostsState(
      posts: posts ?? this.posts,
      isLoading: isLoading ?? this.isLoading,
      hasMore: hasMore ?? this.hasMore,
      error: error,
    );
  }
}

class ForumPostsNotifier extends StateNotifier<ForumPostsState> {
  final ApiService _apiService = ApiService();
  final Ref _ref;

  ForumPostsNotifier(this._ref) : super(ForumPostsState()) {
    // Initial load will be triggered by UI
  }

  Future<void> loadPosts({bool isRefresh = false}) async {
    if (state.isLoading || (!isRefresh && !state.hasMore)) return;

    state = state.copyWith(isLoading: true, error: null);

    try {
      final city = _ref.read(normalizedCityProvider);
      final category = _ref.read(forumCategoryProvider);
      final user = _ref.read(userModelProvider).value;

      debugPrint("FORUM_PROVIDER: Loading posts for city: '$city', category: '$category', isRefresh: $isRefresh");

      // 1. Fetch Forum Posts
      final result = await _apiService.getForumPosts(
        city: city,
        category: category,
        lastPostId: isRefresh ? null : (state.posts.isEmpty ? null : state.posts.last.id),
      ).timeout(const Duration(seconds: 30));

      if (!mounted) return;

      final postsRaw = result['posts'];
      final List<ForumPost> forumPosts = [];
      
      if (postsRaw is List) {
        for (var p in postsRaw) {
          try {
            forumPosts.add(ForumPost.fromMap(p as Map<String, dynamic>));
          } catch (e) {
            debugPrint("FORUM_PROVIDER: Error parsing forum post: $e");
          }
        }
      }

      if (!mounted) return;

      // Sort by date
      forumPosts.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      if (isRefresh && forumPosts.isEmpty) {
        debugPrint("FORUM_PROVIDER: No posts found for city: '$city', category: '$category'");
      }

      state = state.copyWith(
        posts: isRefresh ? forumPosts : [...state.posts, ...forumPosts],
        isLoading: false,
        hasMore: result['hasMore'] ?? false,
      );
    } catch (e) {
      if (!mounted) return;
      debugPrint("FORUM_PROVIDER: Load error: $e");
      String errorMsg = "Connection Error";
      if (e.toString().contains("timeout")) errorMsg = "Request timed out";
      if (e.toString().contains("PermissionDenied")) errorMsg = "Access restricted";
      
      state = state.copyWith(isLoading: false, error: errorMsg);
    }
  }

  void updatePostLocally(ForumPost updatedPost) {
    state = state.copyWith(
      posts: state.posts.map((p) => p.id == updatedPost.id ? updatedPost : p).toList(),
    );
  }
}

final forumPostsProvider = StateNotifierProvider<ForumPostsNotifier, ForumPostsState>((ref) {
  // Watch category and city to reset feed when they change
  ref.watch(forumCategoryProvider);
  ref.watch(normalizedCityProvider);
  
  final notifier = ForumPostsNotifier(ref);
  
  // Auto-trigger initial load in a microtask to avoid 
  // updating state during provider initialization.
  Future.microtask(() => notifier.loadPosts(isRefresh: true));
  
  return notifier;
});

class ForumPostDetailNotifier extends StateNotifier<AsyncValue<ForumPost?>> {
  final String postId;
  final Ref ref;

  ForumPostDetailNotifier(this.postId, this.ref) : super(const AsyncValue.loading()) {
    _initializePost();
  }

  void _initializePost() {
    bool loadedFromCache = false;

    // 1. Instantly pull from the main feed cache to guarantee flawless synchronization
    final feedState = ref.read(forumPostsProvider);
    try {
      final cachedPost = feedState.posts.firstWhere((p) => p.id == postId);
      state = AsyncValue.data(cachedPost);
      loadedFromCache = true;
    } catch (e) {
      // Post was not found in the local feed cache
    }

    // 2. Fetch fresh data from backend
    if (!loadedFromCache) {
      loadPost(); // Full loading spinner if not cached
    } else {
      loadPost(silent: true); // Silent background sync without jumping the UI to loading state!
    }
  }

  Future<void> loadPost({bool silent = false}) async {
    if (!silent) state = const AsyncValue.loading();
    try {
      final result = await ApiService().getForumPostById(postId);
      if (result != null && result['post'] != null) {
        state = AsyncValue.data(ForumPost.fromMap(result['post'] as Map<String, dynamic>));
      } else {
        if (!silent || state.value == null) {
          state = const AsyncValue.data(null);
        }
      }
    } catch (e, st) {
      if (!silent || state.value == null) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  void incrementCommentCountLocally() {
    state.whenData((post) {
      if (post != null) {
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
          likeCount: post.likeCount,
          commentCount: post.commentCount + 1,
          isLikedByMe: post.isLikedByMe,
          createdAt: post.createdAt,
          status: post.status,
          itemTag: post.itemTag,
          isMarketplaceItem: post.isMarketplaceItem,
          metadata: post.metadata,
        );
        state = AsyncValue.data(updatedPost);
      }
    });
  }

  void updatePostLocally(ForumPost updatedPost) {
    state = AsyncValue.data(updatedPost);
  }
}

final forumPostDetailProvider = StateNotifierProvider.family<ForumPostDetailNotifier, AsyncValue<ForumPost?>, String>((ref, postId) {
  return ForumPostDetailNotifier(postId, ref);
});

// --- Forum Comments ---
class ForumCommentsNotifier extends StateNotifier<AsyncValue<List<ForumComment>>> {
  final String postId;
  final ApiService _apiService = ApiService();

  ForumCommentsNotifier(this.postId) : super(const AsyncValue.loading()) {
    loadComments();
  }

  Future<void> loadComments() async {
    try {
      final result = await _apiService.getForumComments(postId: postId);
      final comments = (result['comments'] as List)
          .map((c) => ForumComment.fromMap(c as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(comments);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
  
  void addCommentLocally(ForumComment comment) {
    state.whenData((comments) {
      state = AsyncValue.data([comment, ...comments]);
    });
  }
}

final forumCommentsProvider = StateNotifierProvider.family<ForumCommentsNotifier, AsyncValue<List<ForumComment>>, String>((ref, postId) {
  return ForumCommentsNotifier(postId);
});
