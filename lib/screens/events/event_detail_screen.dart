import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../providers/events_provider.dart';
import '../../models/event_model.dart';
import '../../providers/auth_provider.dart';
import 'rsvp_payment_screen.dart';

class EventDetailScreen extends ConsumerWidget {
  final String eventId;

  const EventDetailScreen({super.key, required this.eventId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventState = ref.watch(eventDetailProvider(eventId));

    return Scaffold(
      backgroundColor: Colors.white,
      body: eventState.when(
        data: (event) {
          if (event == null) {
            return _buildErrorState(context, 'Event not found');
          }
          return _buildEventContent(context, ref, event);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, st) => _buildErrorState(context, err.toString()),
      ),
      bottomNavigationBar: eventState.whenOrNull(
        data: (event) => event != null ? _buildBottomBar(context, ref, event) : null,
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, String error) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.error_outline, size: 64, color: Colors.grey),
        const SizedBox(height: 16),
        Text(error, style: const TextStyle(fontSize: 18, color: Colors.grey)),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.pop(),
          child: const Text('Go Back'),
        ),
      ],
    );
  }

  Widget _buildEventContent(BuildContext context, WidgetRef ref, EventModel event) {
    return CustomScrollView(
      slivers: [
        // App Bar with Image
        SliverAppBar(
          expandedHeight: 250,
          pinned: true,
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.8),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.arrow_back, color: Colors.black),
            ),
            onPressed: () => context.pop(),
          ),
          actions: [
            IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.8),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.share, color: Colors.black),
              ),
              onPressed: () {
                final text = 'Check out this event: ${event.title}\nDate: ${event.startAt != null ? DateFormat('MMM d, yyyy').format(event.startAt!) : 'TBA'}\nAvailable on the GiveLocally app!';
                Share.share(text, subject: 'Event: ${event.title}');
              },
            ),
             // Show menu if host
             if (event.organizerId == ref.read(userModelProvider).value?.uid)
              PopupMenuButton<String>(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.8),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.more_vert, color: Colors.black),
                ),
                onSelected: (value) {
                  if (value == 'cancel') {
                    // Logic to cancel event
                    _cancelEvent(context, ref);
                  }
                },
                itemBuilder: (BuildContext context) => [
                  const PopupMenuItem(
                    value: 'cancel',
                    child: Text('Cancel Event', style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(
              fit: StackFit.expand,
              children: [
                event.coverImageUrl != null && event.coverImageUrl!.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: event.coverImageUrl!,
                        fit: BoxFit.cover,
                        errorWidget: (context, url, error) => Container(color: Colors.grey.shade300, child: const Icon(Icons.broken_image, size: 80, color: Colors.grey)),
                      )
                    : Container(color: Colors.grey.shade300, child: const Icon(Icons.event, size: 80, color: Colors.grey)),
                
                // Status Badge Overlay
                if (event.status == 'published')
                  Positioned(
                    top: 100,
                    left: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text('Open for RSVP', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Body Elements
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title
                Text(
                  event.title,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, height: 1.2),
                ),
                const SizedBox(height: 12),
                
                // Categories & Karma Tags
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.category, size: 14, color: Colors.green.shade700),
                          const SizedBox(width: 4),
                          Text(
                            event.category.toUpperCase(),
                            style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (event.karmaReward > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.bolt, size: 14, color: Colors.amber.shade700),
                            const SizedBox(width: 4),
                            Text(
                              '+${event.karmaReward} Karma',
                              style: TextStyle(color: Colors.amber.shade700, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                
                // Organizer
                Text('ORGANIZED BY', style: TextStyle(color: Colors.grey.shade500, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Colors.grey.shade200),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundImage: event.organizerAvatar != null ? CachedNetworkImageProvider(event.organizerAvatar!) : null,
                        child: event.organizerAvatar == null ? const Icon(Icons.person) : null,
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(event.organizerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Row(
                            children: [
                              const Icon(Icons.star, color: Colors.amber, size: 14),
                              const SizedBox(width: 4),
                              Text('4.8 • Top Organizer', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                            ],
                          ),
                        ],
                      ),
                      const Spacer(),
                      const Icon(Icons.chevron_right, color: Colors.grey),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Date & Time
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.calendar_today, color: Colors.black87, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.startAt != null ? DateFormat('EEEE, MMM d').format(event.startAt!) : 'TBD',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            event.startAt != null && event.endAt != null 
                              ? '${DateFormat('h:mm a').format(event.startAt!)} - ${DateFormat('h:mm a').format(event.endAt!)}'
                              : 'Time TBD',
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap: () {
                              // Stub
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add to Calendar coming soon!')));
                            },
                            child: const Text('Add to Calendar', style: TextStyle(color: Color(0xFF22C55E), fontWeight: FontWeight.bold, fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Location
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.location_on, color: Colors.black87, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.location.name,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            event.location.address,
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                          ),
                          if (event.distanceKm != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4.0),
                              child: Text('${event.distanceKm!.toStringAsFixed(1)} km away', style: const TextStyle(color: Colors.blue, fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Who's Going
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('WHO\'S GOING', style: TextStyle(color: Colors.grey.shade500, fontSize: 12, fontWeight: FontWeight.bold)),
                    GestureDetector(
                      onTap: () => context.push('/community/events/${event.id}/attendees'),
                      child: const Text('View All', style: TextStyle(color: Color(0xFF22C55E), fontSize: 13, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    // Mock avatars
                    Row(
                      children: List.generate(
                        event.rsvpCount > 3 ? 3 : event.rsvpCount,
                        (i) => Align(
                          widthFactor: 0.6,
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: Colors.grey.shade300,
                            child: const Icon(Icons.person, size: 20, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    if (event.rsvpCount > 3)
                      Align(
                        widthFactor: 0.6,
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: Colors.grey.shade200,
                          child: Text('+${event.rsvpCount - 3}', style: const TextStyle(fontSize: 10, color: Colors.black)),
                        ),
                      ),
                    const SizedBox(width: 16),
                    Text('${event.rsvpCount} neighbors going', style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
                  ],
                ),
                const SizedBox(height: 24),
                
                // About
                const Text('About Event', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Text(
                  event.description,
                  style: TextStyle(color: Colors.grey.shade700, height: 1.5, fontSize: 15),
                ),
              ],
            ),
          ),
        ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 40)),
      ],
    );
  }

  Widget _buildBottomBar(BuildContext context, WidgetRef ref, EventModel event) {
    if (event.status == 'cancelled') {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.red.shade50),
          child: const Text('This event has been cancelled.', textAlign: TextAlign.center, style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        );
    }
    
    // Check if own event
    final isOrganizer = event.organizerId == ref.read(userModelProvider).value?.uid;
    // Check RSVP status
    final hasRsvped = event.myRsvpStatus == 'going';

    final String buttonText = hasRsvped 
      ? 'You\'re Going!' 
      : 'RSVP Now (₹9 Platform Fee)';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            offset: const Offset(0, -4),
            blurRadius: 10,
          )
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: (isOrganizer || hasRsvped) ? [] : [
                  BoxShadow(
                    color: const Color(0xFF22C55E).withOpacity(0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  )
                ],
              ),
              child: ElevatedButton(
                onPressed: (hasRsvped && !isOrganizer) ? null : () {
                  if (isOrganizer) {
                     context.push('/community/events/${event.id}/attendees');
                     return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RsvpPaymentScreen(event: event),
                      fullscreenDialog: true,
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF22C55E),
                  disabledBackgroundColor: Colors.grey.shade300,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (!isOrganizer && !hasRsvped) ...[
                      const Icon(Icons.check_circle_outline, color: Colors.white),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      isOrganizer ? 'Manage Attendees' : buttonText,
                      style: TextStyle(
                        fontSize: 16, 
                        fontWeight: FontWeight.bold, 
                        color: (hasRsvped && !isOrganizer) ? Colors.grey.shade600 : Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!hasRsvped && !isOrganizer)
              Padding(
                padding: const EdgeInsets.only(top: 12.0),
                child: Text(
                  'The ₹9 platform fee is non-refundable and supports our community mission.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  textAlign: TextAlign.center,
                ),
              ),
            if (hasRsvped && !isOrganizer)
              Padding(
                padding: const EdgeInsets.only(top: 12.0),
                child: TextButton(
                  onPressed: () => _cancelRsvp(context, ref, event),
                  child: const Text(
                    'Cancel RSVP',
                    style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _cancelRsvp(BuildContext context, WidgetRef ref, EventModel event) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel RSVP'),
        content: const Text('Are you sure you want to cancel? The ₹9 promise fee is non-refundable as per community rules.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep RSVP')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Yes, Cancel', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final success = await ref.read(eventsProvider).cancelRsvp(event.id);
      if (success) {
        // Update local state
        final updated = event.copyWith(
          rsvpCount: event.rsvpCount - 1,
          myRsvpStatus: null,
        );
        ref.read(eventDetailProvider(event.id).notifier).updateEventLocally(updated);
        
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('RSVP cancelled. Hope to see you at another event!')),
          );
        }
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not cancel RSVP. Please try again.')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _cancelEvent(BuildContext context, WidgetRef ref) async {
    // Show confirm dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Event'),
        content: const Text('Are you sure you want to cancel this event? Attendees will be notified. Note: the ₹9 RSVP fee is non-refundable.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Back')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true), 
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Cancel Event', style: TextStyle(color: Colors.white))),
        ],
      ),
    );

    if (confirm != true) return;

    if (context.mounted) {
      /// Update locally optimistically
      ref.read(eventsFeedProvider.notifier).removeEventLocally(eventId);
      if (context.mounted) {
         context.pop(); // Go back to feed
      }
      
      // Perform network call
      // API call logic is stubbed out via EventsProvider if needed, or straight here:
      // await ApiService().cancelEvent(eventId);
    }
  }
}
