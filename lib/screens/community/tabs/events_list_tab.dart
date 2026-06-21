import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import '../../../providers/events_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../models/event_model.dart';

class EventsListTab extends ConsumerWidget {
  const EventsListTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(eventsFeedProvider);
    final notifier = ref.read(eventsFeedProvider.notifier);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Row(
              children: [
                _buildFilterChip('All Events', 'all', notifier.currentCategory, notifier),
                const SizedBox(width: 8),
                _buildFilterChip('Cleanups', 'cleanup', notifier.currentCategory, notifier),
                const SizedBox(width: 8),
                _buildFilterChip('Upcycling', 'upcycling', notifier.currentCategory, notifier),
                const SizedBox(width: 8),
                _buildFilterChip('Workshops', 'workshop', notifier.currentCategory, notifier),
                const SizedBox(width: 8),
                _buildFilterChip('Drives', 'drive', notifier.currentCategory, notifier),
                const SizedBox(width: 8),
                _buildFilterChip('Other', 'other', notifier.currentCategory, notifier),
              ],
            ),
          ),
          
          // List View
          Expanded(
            child: state.isLoading && state.events.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : state.events.isEmpty
                    ? Center(
                        child: Text(
                          'No events found.',
                          style: TextStyle(color: Colors.grey.shade500),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => notifier.loadEvents(isRefresh: true),
                        child: ListView.separated(
                          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 80, top: 8),
                          itemCount: state.events.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 16),
                          itemBuilder: (context, index) {
                            final event = state.events[index];
                            return _EventCard(event: event);
                          },
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          final user = ref.read(userModelProvider).value;
          final karma = user?.karmaPoints ?? 0;
          if (karma < 70) {
            showDialog(
              context: context,
              builder: (_) => AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                title: const Row(
                  children: [
                    Icon(Icons.lock_outline, color: Color(0xFF22C55E)),
                    SizedBox(width: 8),
                    Text('Karma Required'),
                  ],
                ),
                content: RichText(
                  text: TextSpan(
                    style: const TextStyle(color: Colors.black87, fontSize: 14),
                    children: [
                      const TextSpan(text: 'You need at least '),
                      const TextSpan(
                        text: '70 karma points',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF22C55E)),
                      ),
                      const TextSpan(text: ' to host an event.\n\nYour current karma: '),
                      TextSpan(
                        text: '$karma pts',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const TextSpan(text: '\n\nEarn karma by donating items and helping others in the community!'),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('OK'),
                  ),
                ],
              ),
            );
            return;
          }
          context.push('/community/events/create');
        },
        backgroundColor: const Color(0xFF22C55E),
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, String currentCategory, EventsFeedNotifier notifier) {
    final isSelected = currentCategory == value;
    return GestureDetector(
      onTap: () => notifier.setCategoryFilter(value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF22C55E) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF22C55E) : Colors.grey.shade300,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey.shade700,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  final EventModel event;

  const _EventCard({required this.event});

  @override
  Widget build(BuildContext context) {
    // Format Month and Day for the badge
    String mon = '---';
    String day = '--';
    if (event.startAt != null) {
      mon = DateFormat('MMM').format(event.startAt!).toUpperCase();
      day = DateFormat('dd').format(event.startAt!);
    }

    // Format Full info string e.g. "Sat, 8:00 AM"
    String timeInfo = '';
    if (event.startAt != null) {
      timeInfo = DateFormat('EEE, h:mm a').format(event.startAt!);
    }

    return GestureDetector(
      onTap: () => context.push('/community/events/${event.id}'),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Image with date badge
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                  child: event.coverImageUrl != null && event.coverImageUrl!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: event.coverImageUrl!,
                          height: 140,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Container(
                            height: 140,
                            color: Colors.grey.shade200,
                          ),
                          errorWidget: (context, url, error) => Container(
                            height: 140,
                            color: Colors.grey.shade200,
                            child: const Icon(Icons.image_not_supported),
                          ),
                        )
                      : Container(
                          width: double.infinity,
                          height: 140,
                          color: Colors.grey.shade300,
                          child: const Icon(Icons.event, size: 40, color: Colors.grey),
                        ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        )
                      ],
                    ),
                    child: Column(
                      children: [
                        Text(
                          mon,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.black54,
                          ),
                        ),
                        Text(
                          day,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            
            // Content
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Category & Time
                  Row(
                    children: [
                      Text(
                        event.category.toUpperCase(),
                        style: const TextStyle(
                          color: Color(0xFF22C55E),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "•",
                        style: TextStyle(color: Colors.grey.shade400),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        timeInfo,
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  
                  // Title
                  Text(
                    event.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  
                  // Location
                  Row(
                    children: [
                      Icon(Icons.location_on, size: 14, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          event.location.name.isNotEmpty 
                              ? event.location.name 
                              : event.location.address,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  // Organizer & RSVP
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundImage: event.organizerAvatar != null 
                            ? CachedNetworkImageProvider(event.organizerAvatar!)
                            : null,
                        child: event.organizerAvatar == null 
                            ? const Icon(Icons.person, size: 14) 
                            : null,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Hosted by ',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                      Text(
                        event.organizerName,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      if (event.requireRsvp)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF22C55E).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF22C55E).withOpacity(0.5)),
                          ),
                          child: Row(
                            children: const [
                              Icon(Icons.how_to_reg, size: 12, color: Color(0xFF22C55E)),
                              SizedBox(width: 4),
                              Text(
                                'RSVP',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: Color(0xFF22C55E),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (event.rsvpCount > 0)
                        Text(
                          '+${event.rsvpCount} going',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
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
}
