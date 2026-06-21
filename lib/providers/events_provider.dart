import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../models/event_model.dart';
import '../services/api_service.dart';
import '../services/geolocation_service.dart';
import 'auth_provider.dart';
import 'app_config_provider.dart';

class EventsState {
  final List<EventModel> events;
  final bool isLoading;
  final bool hasMore;
  final String? error;

  EventsState({
    this.events = const [],
    this.isLoading = false,
    this.hasMore = true,
    this.error,
  });

  EventsState copyWith({
    List<EventModel>? events,
    bool? isLoading,
    bool? hasMore,
    String? error,
  }) {
    return EventsState(
      events: events ?? this.events,
      isLoading: isLoading ?? this.isLoading,
      hasMore: hasMore ?? this.hasMore,
      error: error,
    );
  }
}

class EventsFeedNotifier extends StateNotifier<EventsState> {
  final Ref ref;
  final ApiService _apiService = ApiService();
  
  String _categoryFilter = 'all';

  EventsFeedNotifier(this.ref) : super(EventsState()) {
    loadEvents(isRefresh: true);
  }

  void setCategoryFilter(String category) {
    if (_categoryFilter == category) return;
    _categoryFilter = category;
    loadEvents(isRefresh: true);
  }
  
  String get currentCategory => _categoryFilter;

  Future<void> loadEvents({bool isRefresh = false}) async {
    if (state.isLoading) return;
    if (!isRefresh && !state.hasMore) return;

    state = state.copyWith(isLoading: true, error: null);

    try {
      // Get real device location
      double lat = 19.0760; // Mumbai fallback
      double lng = 72.8777;
      try {
        final pos = await GeolocationService.getCurrentPosition();
        if (pos != null) {
          lat = pos.latitude;
          lng = pos.longitude;
          debugPrint('EVENTS_PROVIDER: Using GPS location: $lat, $lng');
        } else {
          debugPrint('EVENTS_PROVIDER: GPS unavailable, using Mumbai fallback');
        }
      } catch (locErr) {
        debugPrint('EVENTS_PROVIDER: Location error: $locErr, using fallback');
      }

      final radiusKm = ref.read(appConfigProvider).value?.eventRadiusKm ??
          AppRadiusConfig.fallback.eventRadiusKm;

      debugPrint('EVENTS_PROVIDER: Fetching events lat=$lat lng=$lng radius=${radiusKm}km');
      final result = await _apiService.getEvents(
        latitude: lat,
        longitude: lng,
        radiusKm: radiusKm,
        limit: 20,
      );

      debugPrint('EVENTS_PROVIDER: Raw result keys: ${result.keys.toList()}');
      debugPrint('EVENTS_PROVIDER: Raw result: $result');

      final eventsData = result['events'] as List<dynamic>? ?? [];
      final hasMore = result['hasMore'] as bool? ?? false;

      debugPrint('EVENTS_PROVIDER: Parsed ${eventsData.length} events from response');

      var parsedEvents = <EventModel>[];
      for (var e in eventsData) {
        try {
          parsedEvents.add(EventModel.fromMap(e as Map<String, dynamic>));
        } catch (parseErr) {
          debugPrint('EVENTS_PROVIDER: Failed to parse event: $parseErr');
          debugPrint('EVENTS_PROVIDER: Raw event data: $e');
        }
      }

      debugPrint('EVENTS_PROVIDER: Successfully parsed ${parsedEvents.length} events');
      
      // Filter by category locally if needed
      if (_categoryFilter != 'all') {
        parsedEvents = parsedEvents.where((e) {
          final pCat = e.category.toLowerCase().trim();
          final fCat = _categoryFilter.toLowerCase().trim();
          return pCat == fCat;
        }).toList();
      }

      state = state.copyWith(
        events: isRefresh ? parsedEvents : [...state.events, ...parsedEvents],
        hasMore: hasMore,
        isLoading: false,
      );
    } catch (e) {
      debugPrint('EVENTS_PROVIDER: LOAD ERROR: $e');
      state = state.copyWith(
        error: e.toString(),
        isLoading: false,
      );
    }
  }

  void updateEventLocally(EventModel updatedEvent) {
    final index = state.events.indexWhere((e) => e.id == updatedEvent.id);
    if (index != -1) {
      final newEvents = List<EventModel>.from(state.events);
      newEvents[index] = updatedEvent;
      state = state.copyWith(events: newEvents);
    }
  }
  
  void removeEventLocally(String eventId) {
    final newEvents = state.events.where((e) => e.id != eventId).toList();
    state = state.copyWith(events: newEvents);
  }
}

final eventsFeedProvider = StateNotifierProvider<EventsFeedNotifier, EventsState>((ref) {
  return EventsFeedNotifier(ref);
});

class EventsActions {
  final Ref ref;
  final ApiService _apiService = ApiService();

  EventsActions(this.ref);

  Future<bool> cancelRsvp(String eventId) async {
    try {
      // Use the payment service from the plugin for RSVP actions
      // or implement here if preferred. 
      // Since it involves Cloud Functions, ApiService or PaymentService is fine.
      // I'll add it to ApiService for consistency with other event calls.
      final result = await FirebaseFunctions.instanceFor(region: 'asia-southeast1')
          .httpsCallable('cancelRsvp')
          .call({'eventId': eventId});
      
      return result.data['success'] == true;
    } catch (e) {
      debugPrint('EVENTS_PROVIDER: cancelRsvp ERROR: $e');
      return false;
    }
  }

  Future<bool> checkInRsvp(String eventId, String userId) async {
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'asia-southeast1')
          .httpsCallable('checkInRsvp')
          .call({'eventId': eventId, 'userId': userId});
      
      return result.data['success'] == true;
    } catch (e) {
      debugPrint('EVENTS_PROVIDER: checkInRsvp ERROR: $e');
      return false;
    }
  }
}

final eventsProvider = Provider<EventsActions>((ref) {
  return EventsActions(ref);
});

class EventDetailNotifier extends StateNotifier<AsyncValue<EventModel?>> {
  final String eventId;
  final Ref ref;

  EventDetailNotifier(this.eventId, this.ref) : super(const AsyncValue.loading()) {
    _init();
  }

  void _init() {
    bool loadedFromCache = false;
    final feedState = ref.read(eventsFeedProvider);
    
    try {
      final cachedEvent = feedState.events.firstWhere((e) => e.id == eventId);
      state = AsyncValue.data(cachedEvent);
      loadedFromCache = true;
    } catch (_) {}

    if (!loadedFromCache) {
      loadEvent();
    } else {
      loadEvent(silent: true);
    }
  }

  Future<void> loadEvent({bool silent = false}) async {
    if (!silent) state = const AsyncValue.loading();
    try {
      double lat = 19.0760; // Mumbai fallback
      double lng = 72.8777;
      try {
        final pos = await GeolocationService.getCurrentPosition();
        if (pos != null) {
          lat = pos.latitude;
          lng = pos.longitude;
        }
      } catch (_) {}

      final result = await ApiService().getEventById(
        eventId: eventId,
        latitude: lat,
        longitude: lng,
      );
      
      if (result != null && result['event'] != null) {
        state = AsyncValue.data(EventModel.fromMap(result['event'] as Map<String, dynamic>));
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

  void updateEventLocally(EventModel updatedEvent) {
    state = AsyncValue.data(updatedEvent);
    ref.read(eventsFeedProvider.notifier).updateEventLocally(updatedEvent);
  }
}

final eventDetailProvider = StateNotifierProvider.family<EventDetailNotifier, AsyncValue<EventModel?>, String>((ref, eventId) {
  return EventDetailNotifier(eventId, ref);
});
