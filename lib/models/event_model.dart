import 'package:cloud_firestore/cloud_firestore.dart';

class EventLocation {
  final String name;
  final String address;
  final double latitude;
  final double longitude;

  EventLocation({
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  factory EventLocation.fromMap(Map<String, dynamic> map) {
    return EventLocation(
      name: map['name'] ?? '',
      address: map['address'] ?? '',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
    };
  }
}

class EventModel {
  final String id;
  final String title;
  final String description;
  final String category;
  final String status;
  final String? coverImageUrl;
  
  final DateTime? startAt;
  final DateTime? endAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  
  final EventLocation location;
  
  final String organizerId;
  final String organizerName;
  final String? organizerAvatar;
  final int organizerKarma;
  
  final bool requireRsvp;
  final double rsvpFee;
  final int karmaReward;
  final int rsvpCount;
  
  final double? distanceKm;
  final String? myRsvpStatus;

  EventModel({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.status,
    this.coverImageUrl,
    this.startAt,
    this.endAt,
    this.createdAt,
    this.updatedAt,
    required this.location,
    required this.organizerId,
    required this.organizerName,
    this.organizerAvatar,
    required this.organizerKarma,
    this.requireRsvp = false,
    this.rsvpFee = 0.0,
    this.karmaReward = 0,
    this.rsvpCount = 0,
    this.distanceKm,
    this.myRsvpStatus,
  });

  factory EventModel.fromMap(Map<String, dynamic> map, {String? docId}) {
    // Handle nested location
    EventLocation? loc;
    if (map['location'] != null) {
      loc = EventLocation.fromMap(map['location']);
    } else {
      // Fallback to flat fields if location object not present
      loc = EventLocation(
        name: map['location_name'] ?? '',
        address: map['location_address'] ?? '',
        latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      );
    }

    // Helper for timestamps
    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      if (val is Timestamp) return val.toDate();
      if (val is String) return DateTime.tryParse(val);
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is Map) {
        if (val['_seconds'] != null) {
          return DateTime.fromMillisecondsSinceEpoch(val['_seconds'] * 1000);
        } else if (val['seconds'] != null) {
          return DateTime.fromMillisecondsSinceEpoch(val['seconds'] * 1000);
        }
      }
      return null;
    }

    return EventModel(
      id: docId ?? map['id'] ?? '',
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      category: map['category'] ?? 'other',
      status: map['status'] ?? 'published',
      coverImageUrl: map['coverImageUrl'] ?? map['cover_image_url'] ?? map['cover_image'] ?? map['imageUrl'] ?? map['image_url'] ?? map['image'] ?? ((map['images'] is List && (map['images'] as List).isNotEmpty) ? (map['images'] as List)[0] : null),
      startAt: parseDate(map['startAt'] ?? map['start_at']),
      endAt: parseDate(map['endAt'] ?? map['end_at']),
      createdAt: parseDate(map['createdAt'] ?? map['created_at']),
      updatedAt: parseDate(map['updatedAt'] ?? map['updated_at']),
      location: loc,
      organizerId: map['organizerId'] ?? map['organizer_id'] ?? '',
      organizerName: map['organizerName'] ?? map['organizer_name'] ?? map['userName'] ?? 'Anonymous',
      organizerAvatar: map['organizerAvatar'] ?? map['organizer_avatar'] ?? map['userAvatar'],
      organizerKarma: (map['organizerKarma'] ?? map['organizer_karma'] as num?)?.toInt() ?? 0,
      requireRsvp: map['requireRsvp'] ?? map['require_rsvp'] ?? false,
      rsvpFee: (map['rsvpFee'] ?? map['rsvp_fee'] as num?)?.toDouble() ?? 0.0,
      karmaReward: (map['karmaReward'] ?? map['karma_reward'] as num?)?.toInt() ?? 0,
      rsvpCount: (map['rsvpCount'] ?? map['rsvp_count'] as num?)?.toInt() ?? 0,
      distanceKm: (map['distanceKm'] ?? map['distance_km'] as num?)?.toDouble(),
      myRsvpStatus: map['myRsvpStatus'] ?? map['my_rsvp_status'],
    );
  }

  EventModel copyWith({
    String? title,
    String? description,
    String? category,
    String? status,
    String? coverImageUrl,
    int? rsvpCount,
    double? distanceKm,
    String? myRsvpStatus,
  }) {
    return EventModel(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      status: status ?? this.status,
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
      startAt: startAt,
      endAt: endAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
      location: location,
      organizerId: organizerId,
      organizerName: organizerName,
      organizerAvatar: organizerAvatar,
      organizerKarma: organizerKarma,
      requireRsvp: requireRsvp,
      rsvpFee: rsvpFee,
      karmaReward: karmaReward,
      rsvpCount: rsvpCount ?? this.rsvpCount,
      distanceKm: distanceKm ?? this.distanceKm,
      myRsvpStatus: myRsvpStatus ?? this.myRsvpStatus,
    );
  }
}
