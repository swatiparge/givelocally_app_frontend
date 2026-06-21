import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../providers/notification_provider.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(notificationNotifierProvider.notifier).clearNewNotificationFlag();
    });
  }

  Future<void> _loadNotifications() async {
    ref.read(notificationNotifierProvider.notifier).reinitStream();
  }

  @override
  Widget build(BuildContext context) {
    final notificationState = ref.watch(notificationNotifierProvider);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          "Notifications",
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => context.pop(),
        ),
        actions: [
          if (notificationState.unreadCount > 0)
            TextButton(
              onPressed: () {
                ref.read(notificationNotifierProvider.notifier).markAllAsRead();
              },
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadNotifications,
        child: _buildBody(notificationState),
      ),
    );
  }

  Widget _buildBody(NotificationState state) {
    if (state.isLoading && state.notifications.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null && state.notifications.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              "Couldn't load notifications",
              style: TextStyle(color: Colors.grey[600], fontSize: 16),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadNotifications,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (state.notifications.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: state.notifications.length,
      itemBuilder: (context, index) {
        final notification = state.notifications[index];
        return _buildNotificationItem(notification);
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.notifications_none, size: 80, color: Colors.grey[300]),
            const SizedBox(height: 20),
            const Text(
              "No notifications yet",
              style: TextStyle(
                fontSize: 18,
                color: Colors.black87,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "You'll be notified when someone lists a nearby item, requests something, or sends you a message.",
              style: TextStyle(color: Colors.grey[500], fontSize: 14, height: 1.5),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationItem(Map<String, dynamic> notification) {
    final String type = notification['type'] ?? 'info';
    final String body = notification['body'] ?? '';
    final String title = notification['title'] ?? '';
    final String receiverName = notification['receiverName'] ?? 'Someone';
    final String senderName =
        notification['senderName'] ?? notification['userName'] ?? 'Someone';
    final String time = _formatTime(notification['timestamp']);
    final bool isRead = notification['isRead'] ?? false;
    final String notificationId = notification['id'] ?? '';

    String displayBody = body;
    if (type == 'reservation') {
      displayBody = body
          .replaceAll('Someone', receiverName)
          .replaceAll('your item', 'your ${notification['title'] ?? 'item'}');
    } else {
      displayBody = body.replaceAll('Someone', senderName);
    }

    return InkWell(
      onTap: () {
        _handleNotificationTap(notification);
        if (!isRead && notificationId.isNotEmpty) {
          ref
              .read(notificationNotifierProvider.notifier)
              .markAsRead(notificationId);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isRead ? Colors.white : Colors.green.withValues(alpha: 0.05),
          border: Border(bottom: BorderSide(color: Colors.grey[100]!)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildIconForType(type),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title.isNotEmpty)
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.black87,
                      ),
                    ),
                  if (title.isNotEmpty) const SizedBox(height: 4),
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 15,
                        color: Colors.black87,
                        height: 1.4,
                      ),
                      children: _parseBody(displayBody),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    time,
                    style: TextStyle(color: Colors.grey[500], fontSize: 13),
                  ),
                ],
              ),
            ),
            if (!isRead)
              Container(
                margin: const EdgeInsets.only(top: 4),
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _handleNotificationTap(Map<String, dynamic> notification) {
    final String? donationId = notification['donationId'];
    final String type = notification['type'] ?? '';

    switch (type) {
      case 'chat':
      case 'new_message':
      case 'message':
        if (donationId != null) {
          context.push(
            '/chat/$donationId',
            extra: {
              'donationId': donationId,
              'itemName':
                  notification['itemName'] ?? notification['title'] ?? 'Item',
              'itemImage': notification['itemImage'] ?? notification['image'],
              'requesterId':
                  notification['senderId'] ?? notification['requesterId'],
            },
          );
        }
        break;

      case 'nearby_donation':
      case 'donation_listed':
      case 'new_donation':
      case 'donation_reserved':
      case 'reservation':
      case 'acceptance':
      case 'payment':
      case 'pickup_code':
      case 'pickup_complete':
      case 'received_item':
      case 'item_request':
      case 'blood_approved':
        if (donationId != null) {
          context.push(
            '/donation-detail',
            extra: {
              'id': donationId,
              'title': notification['title'] ?? 'Details',
              ...notification,
            },
          );
        }
        break;

      default:
        if (donationId != null) {
          context.push(
            '/donation-detail',
            extra: {
              'id': donationId,
              'title': notification['title'] ?? 'Details',
              ...notification,
            },
          );
        }
    }
  }

  List<TextSpan> _parseBody(String body) {
    final parts = body.split(' ');
    return parts.map((part) {
      final isImportant = part.startsWith('*') && part.endsWith('*');
      final text = isImportant ? part.replaceAll('*', '') : part;
      return TextSpan(
        text: "$text ",
        style: TextStyle(
          fontWeight: isImportant ? FontWeight.bold : FontWeight.normal,
        ),
      );
    }).toList();
  }

  Widget _buildIconForType(String type) {
    IconData iconData;
    Color bgColor;
    Color iconColor;

    switch (type) {
      case 'nearby_donation':
        iconData = Icons.location_on;
        bgColor = Colors.green[50]!;
        iconColor = Colors.green;
        break;
      case 'acceptance':
      case 'donation_reserved':
      case 'reservation':
        iconData = Icons.bookmark_added;
        bgColor = Colors.green[50]!;
        iconColor = Colors.green;
        break;
      case 'donation_listed':
      case 'new_donation':
        iconData = Icons.card_giftcard;
        bgColor = Colors.orange[50]!;
        iconColor = Colors.orange;
        break;
      case 'item_request':
        iconData = Icons.campaign_outlined;
        bgColor = Colors.blue[50]!;
        iconColor = Colors.blue;
        break;
      case 'pickup_code':
      case 'pickup_complete':
      case 'received_item':
        iconData = Icons.check_circle_outline;
        bgColor = Colors.amber[50]!;
        iconColor = Colors.amber[700]!;
        break;
      case 'blood_approved':
        iconData = Icons.bloodtype_outlined;
        bgColor = Colors.red[50]!;
        iconColor = Colors.red;
        break;
      case 'karma':
        iconData = Icons.stars;
        bgColor = Colors.purple[50]!;
        iconColor = Colors.purple;
        break;
      case 'chat':
      case 'new_message':
      case 'message':
        iconData = Icons.chat_bubble_outline;
        bgColor = Colors.teal[50]!;
        iconColor = Colors.teal;
        break;
      default:
        iconData = Icons.notifications_outlined;
        bgColor = Colors.grey[100]!;
        iconColor = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
      child: Icon(iconData, color: iconColor, size: 24),
    );
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp == null) return '';

    DateTime dt;
    if (timestamp is String) {
      dt = DateTime.tryParse(timestamp) ?? DateTime.now();
    } else if (timestamp is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    } else if (timestamp is DateTime) {
      dt = timestamp;
    } else {
      return '';
    }

    final now = DateTime.now();
    final difference = now.difference(dt);

    if (difference.inMinutes < 1) return "Just now";
    if (difference.inMinutes < 60) {
      return "${difference.inMinutes}m ago";
    }
    if (difference.inHours < 24) {
      return "${difference.inHours}h ago";
    }
    if (difference.inDays == 1) {
      return "Yesterday, ${DateFormat.jm().format(dt)}";
    }
    return DateFormat('MMM d').format(dt);
  }
}
