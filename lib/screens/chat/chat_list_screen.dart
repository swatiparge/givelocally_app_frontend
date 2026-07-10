import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../providers/providers.dart';
import '../../providers/chat_provider.dart';
import 'chat_screen.dart';

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  String _selectedFilter = 'All';
  final List<String> _filters = ['All', 'Donating', 'Receiving'];
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatListAsync = ref.watch(chatListProvider);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Messages',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w900,
                fontSize: 26,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '3 unread conversations',
              style: TextStyle(
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildFilterChips(chatListAsync.value),
          _buildRecentHeader(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(chatListProvider.notifier).refreshChats(force: true),
              child: chatListAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 48,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 16),
                      Text('Error loading chats: $err'),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => ref
                            .read(chatListProvider.notifier)
                            .loadChats(filter: 'all'),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
                data: (chats) {
                  // Filter by Selected Tab
                  var filteredChats = chats.where((c) {
                    final isDonating = c['isDonating'] ?? true;
                    if (_selectedFilter == 'Donating' && !isDonating) return false;
                    if (_selectedFilter == 'Receiving' && isDonating) return false;
                    return true;
                  }).toList();

                  // Filter by Search Query
                  final query = _searchController.text.toLowerCase();
                  if (query.isNotEmpty) {
                    filteredChats = filteredChats.where((c) {
                      final otherUser = c['otherUser'];
                      String otherUserName = "User";
                      if (otherUser is Map<String, dynamic>) {
                        otherUserName = otherUser['name']?.toString() ?? "User";
                      } else if (otherUser is String) {
                        otherUserName = otherUser;
                      }
                      
                      final title = c['itemTitle']?.toString() ?? c['donationTitle']?.toString() ?? c['title']?.toString() ?? "";
                      final lastMessage = c['lastMessage']?.toString() ?? "";

                      return otherUserName.toLowerCase().contains(query) ||
                             title.toLowerCase().contains(query) ||
                             lastMessage.toLowerCase().contains(query);
                    }).toList();
                  }

                  return filteredChats.isEmpty
                      ? _buildEmptyState()
                      : ListView.separated(
                          padding: const EdgeInsets.only(top: 0, bottom: 20),
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: filteredChats.length,
                          separatorBuilder: (context, index) => const Divider(
                            height: 1,
                            color: Color(0xFFF0F0F0),
                          ),
                          itemBuilder: (context, index) =>
                              _buildChatTile(context, ref, filteredChats[index]),
                        );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: TextField(
        controller: _searchController,
        onChanged: (val) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Search conversations...',
          hintStyle: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w500, fontSize: 15),
          prefixIcon: Icon(Icons.search, color: Colors.grey.shade500),
          filled: true,
          fillColor: const Color(0xFFF9F9F9),
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF235340)),
          ),
        ),
      ),
    );
  }

  Widget _buildRecentHeader() {
    return Container(
      color: const Color(0xFFF6F8F6),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Text(
            'RECENT',
            style: TextStyle(
              color: Color(0xFF9E9E9E),
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Divider(color: Colors.grey.shade300, thickness: 1)),
        ],
      ),
    );
  }

  Widget _buildFilterChips(List<Map<String, dynamic>>? chats) {
    int allCount = chats?.length ?? 0;
    int donatingCount = chats?.where((c) => (c['isDonating'] ?? true) == true).length ?? 0;
    int receivingCount = chats?.where((c) => (c['isDonating'] ?? true) == false).length ?? 0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
      child: Row(
        children: _filters.map((filter) {
          final isSelected = _selectedFilter == filter;
          String count = filter == 'All' ? allCount.toString() : filter == 'Donating' ? donatingCount.toString() : receivingCount.toString();
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: GestureDetector(
              onTap: () {
                setState(() => _selectedFilter = filter);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF235340) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? Colors.transparent
                        : Colors.grey.shade300,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      filter,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.grey.shade700,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.white.withOpacity(0.2) : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        count,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.grey.shade600,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildChatTile(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> chat,
  ) {
    final currentUserId = ref.read(userIdProvider);
    final donorId = chat['donorId']?.toString();
    final chatRequesterId = chat['requesterId']?.toString();

    // Debug logging
    debugPrint("════════════════════════════════════════");
    debugPrint("CHAT_LIST: currentUserId = $currentUserId");
    debugPrint("CHAT_LIST: donorId = $donorId");
    debugPrint("CHAT_LIST: requesterId = $chatRequesterId");
    debugPrint("CHAT_LIST: isDonating = ${chat['isDonating']}");
    debugPrint("CHAT_LIST: otherUser = ${chat['otherUser']}");
    debugPrint("CHAT_LIST: Full chat data = $chat");

    final donationId = chat['donationId']?.toString() ?? chat['id']?.toString();
    final title =
        chat['itemTitle']?.toString() ??
        chat['donationTitle']?.toString() ??
        chat['title']?.toString() ??
        "Donation Item";

    final otherUser = chat['otherUser'];
    String otherUserName = "User";
    String? otherUserAvatar;
    String? otherUserId;
    bool isVerified = chat['isVerified'] ?? false;

    if (otherUser is Map<String, dynamic>) {
      otherUserName = otherUser['name']?.toString() ?? "User";
      otherUserAvatar = otherUser['avatar']?.toString();
      otherUserId = otherUser['id']?.toString();
    } else if (otherUser is String) {
      otherUserName = otherUser;
    }

    // Try multiple image field names - check for 'images' array first
    String imageUrl = "";
    final imagesArray = chat['images'] ?? chat['donationImages'];
    if (imagesArray is List && imagesArray.isNotEmpty) {
      imageUrl = imagesArray[0]?.toString() ?? "";
    }
    if (imageUrl.isEmpty) {
      imageUrl =
          chat['donationImage']?.toString() ??
          chat['image']?.toString() ??
          chat['itemImage']?.toString() ??
          "";
    }
    debugPrint(
      'CHAT_LIST: donationId=${chat['donationId']}, imageUrl=$imageUrl, imagesArray=$imagesArray',
    );
    final lastMessage = chat['lastMessage']?.toString() ?? "";
    final lastMessageTime = chat['lastMessageTime'] ?? chat['updatedAt'];
    final unreadCount = chat['unreadCount'] ?? 0;

    // UI specific fields to match the provided image
    final bool isDonating = chat['isDonating'] ?? true;
    final String status =
        chat['status'] ?? (unreadCount > 0 ? "Scheduled" : "Active");
    final double? rating = chat['rating'] != null
        ? double.tryParse(chat['rating'].toString())
        : null;

    String? navRequesterId;
    if (currentUserId != null && currentUserId == donorId) {
      navRequesterId = chatRequesterId ?? otherUserId;
    } else {
      navRequesterId = donorId ?? otherUserId ?? chatRequesterId;
    }

    return InkWell(
      onTap: () {
        if (donationId != null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatScreen(
                donationId: donationId,
                itemName: title,
                itemImage: imageUrl,
                requesterId: navRequesterId,
              ),
            ),
          );
        }
      },
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildAvatar(otherUserName, imageUrl, unreadCount > 0),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        otherUserName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isDonating ? const Color(0xFFE8F5E9) : const Color(0xFFE1F5FE),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(isDonating ? Icons.call_made : Icons.call_received, size: 10, color: isDonating ? const Color(0xFF2E7D32) : const Color(0xFF0277BD)),
                            const SizedBox(width: 4),
                            Text(
                              isDonating ? 'DONATING' : 'RECEIVING',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: isDonating ? const Color(0xFF2E7D32) : const Color(0xFF0277BD),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (lastMessageTime != null)
                        Text(
                          _formatTime(lastMessageTime),
                          style: TextStyle(
                            color: unreadCount > 0
                                ? const Color(0xFF2E7D32)
                                : Colors.grey.shade500,
                            fontSize: 12,
                            fontWeight: unreadCount > 0
                                ? FontWeight.w900
                                : FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (unreadCount == 0) ...[
                        const Icon(Icons.done_all, size: 16, color: Color(0xFF2E7D32)),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          lastMessage.isNotEmpty
                              ? lastMessage
                              : "Tap to open chat",
                          style: TextStyle(
                            color: unreadCount > 0
                                ? Colors.black
                                : Colors.black87,
                            fontSize: 14,
                            fontWeight: unreadCount > 0
                                ? FontWeight.w900
                                : FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (unreadCount > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Color(0xFF235340),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            unreadCount.toString(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getAvatarColor(String name) {
    final colors = [
      const Color(0xFF4C6FFF), // Blue
      const Color(0xFF235340), // Dark green
      const Color(0xFFE53935), // Red
      const Color(0xFFF57C00), // Orange
    ];
    int hash = name.codeUnits.fold(0, (prev, curr) => prev + curr);
    return colors[hash % colors.length];
  }

  Widget _buildAvatar(String name, String? imageUrl, bool hasUnread) {
    final String initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';
    final Color bgColor = _getAvatarColor(name);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bgColor,
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (hasUnread)
          Positioned(
            top: 2,
            right: 0,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        if (imageUrl != null && imageUrl.isNotEmpty)
          Positioned(
            bottom: -4,
            right: -6,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: ClipOval(
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return const Center(child: SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF22C55E))));
                  },
                  errorBuilder: (_, __, ___) => Container(color: Colors.grey.shade300),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        children: [
          Container(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.chat_bubble_outline,
                    size: 80,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "No messages yet",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1C1E),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Your conversations will appear here.",
                    style: TextStyle(color: Colors.grey, fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp == null) return '';

    DateTime dt;
    if (timestamp is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(
        timestamp < 10000000000 ? timestamp * 1000 : timestamp,
      );
    } else if (timestamp is String) {
      dt = DateTime.tryParse(timestamp) ?? DateTime.now();
    } else if (timestamp is Map) {
      if (timestamp.containsKey('_seconds')) {
        dt = DateTime.fromMillisecondsSinceEpoch(
          (timestamp['_seconds'] as int) * 1000,
        );
      } else if (timestamp.containsKey('seconds')) {
        dt = DateTime.fromMillisecondsSinceEpoch(
          (timestamp['seconds'] as int) * 1000,
        );
      } else {
        return '';
      }
    } else {
      return '';
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(dt.year, dt.month, dt.day);

    if (date == today) {
      return DateFormat('h:mm a').format(dt);
    } else if (today.difference(date).inDays == 1) {
      return 'Yesterday';
    } else if (today.difference(date).inDays < 7) {
      return DateFormat('EEEE').format(dt);
    } else {
      return DateFormat('MMM d').format(dt);
    }
  }
}
