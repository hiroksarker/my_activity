// Manual JSON serialization for now
import 'pb_dates.dart';

enum ActivityType {
  flight,
  hotel,
  restaurant,
  attraction,
  transport,
  meeting,
  other
}

enum ActivityStatus {
  upcoming,
  active,
  completed,
  cancelled,
  delayed
}

class TravelActivity {
  final String id;
  final String title;
  final String description;
  final DateTime startTime;
  final DateTime endTime;
  final ActivityType type;
  final ActivityStatus status;
  final String location;
  final double? latitude;
  final double? longitude;
  final Map<String, dynamic> details;
  final List<String> attachments;
  final List<String> notes;
  final String userId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const TravelActivity({
    required this.id,
    required this.title,
    required this.description,
    required this.startTime,
    required this.endTime,
    required this.type,
    required this.status,
    required this.location,
    this.latitude,
    this.longitude,
    required this.details,
    required this.attachments,
    required this.notes,
    required this.userId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory TravelActivity.fromJson(Map<String, dynamic> json) {
    return TravelActivity(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      startTime: parsePbDateOr(json['startTime'], DateTime.now()),
      endTime: parsePbDateOr(
        json['endTime'],
        parsePbDateOr(json['startTime'], DateTime.now()),
      ),
      type: ActivityType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => ActivityType.other,
      ),
      status: ActivityStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => ActivityStatus.upcoming,
      ),
      location: json['location'] ?? '',
      // PocketBase returns 0 for an empty number field.
      latitude: _coordinate(json['latitude']),
      longitude: _coordinate(json['longitude']),
      details: json['details'] is Map
          ? Map<String, dynamic>.from(json['details'] as Map)
          : <String, dynamic>{},
      attachments: _stringList(json['attachments']),
      notes: _stringList(json['notes']),
      userId: json['userId'] ?? '',
      createdAt: parsePbDateOr(json['created'] ?? json['createdAt'], DateTime.now()),
      updatedAt: parsePbDateOr(json['updated'] ?? json['updatedAt'], DateTime.now()),
    );
  }

  static double? _coordinate(dynamic value) {
    if (value is! num || value == 0) return null;
    return value.toDouble();
  }

  static List<String> _stringList(dynamic value) {
    if (value is List) return value.map((e) => e.toString()).toList();
    if (value is String && value.isNotEmpty) return [value];
    return const [];
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'startTime': toPbDate(startTime),
      'endTime': toPbDate(endTime),
      'type': type.name,
      'status': status.name,
      'location': location,
      'latitude': latitude,
      'longitude': longitude,
      'details': details,
      'attachments': attachments,
      'notes': notes,
      'userId': userId,
      'created': toPbDate(createdAt),
      'updated': toPbDate(updatedAt),
    };
  }

  TravelActivity copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? startTime,
    DateTime? endTime,
    ActivityType? type,
    ActivityStatus? status,
    String? location,
    double? latitude,
    double? longitude,
    Map<String, dynamic>? details,
    List<String>? attachments,
    List<String>? notes,
    String? userId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TravelActivity(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      type: type ?? this.type,
      status: status ?? this.status,
      location: location ?? this.location,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      details: details ?? this.details,
      attachments: attachments ?? this.attachments,
      notes: notes ?? this.notes,
      userId: userId ?? this.userId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Status based on the clock as well as the stored status. A stored
  /// "upcoming" activity whose time has come is shown as active, and one
  /// whose end time has passed as completed. Cancelled, delayed and
  /// completed activities keep their stored status.
  ActivityStatus effectiveStatusAt(DateTime now) {
    if (status != ActivityStatus.upcoming && status != ActivityStatus.active) {
      return status;
    }
    if (now.isBefore(startTime)) return ActivityStatus.upcoming;
    if (now.isBefore(endTime)) return ActivityStatus.active;
    return ActivityStatus.completed;
  }

  ActivityStatus get effectiveStatus => effectiveStatusAt(DateTime.now());

  // Helper methods
  bool get isActive => status == ActivityStatus.active;
  bool get isUpcoming => status == ActivityStatus.upcoming;
  bool get isCompleted => status == ActivityStatus.completed;
  bool get hasLocation => latitude != null && longitude != null;
  
  Duration get duration => endTime.difference(startTime);
  
  String get statusDisplayName {
    switch (status) {
      case ActivityStatus.upcoming:
        return 'Upcoming';
      case ActivityStatus.active:
        return 'Active';
      case ActivityStatus.completed:
        return 'Completed';
      case ActivityStatus.cancelled:
        return 'Cancelled';
      case ActivityStatus.delayed:
        return 'Delayed';
    }
  }

  String get typeDisplayName {
    switch (type) {
      case ActivityType.flight:
        return 'Flight';
      case ActivityType.hotel:
        return 'Hotel';
      case ActivityType.restaurant:
        return 'Restaurant';
      case ActivityType.attraction:
        return 'Attraction';
      case ActivityType.transport:
        return 'Transport';
      case ActivityType.meeting:
        return 'Meeting';
      case ActivityType.other:
        return 'Other';
    }
  }
}