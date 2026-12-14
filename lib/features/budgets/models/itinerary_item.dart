
class ItineraryItem {
  final int id;
  final int tripId;
  final String activity;  // Main activity name
  final String date;
  final String time;      // Time in 12-hour format (e.g., "09:30 AM")
  final String notes;     // Details for this time slot
  final int sortOrder;    // For ordering within the same activity

  ItineraryItem({
    required this.id,
    required this.tripId,
    required this.activity,
    required this.date,
    required this.time,
    required this.notes,
    this.sortOrder = 0,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tripId': tripId,
      'activity': activity,
      'date': date,
      'time': time,
      'notes': notes,
      'sortOrder': sortOrder,
    };
  }

  factory ItineraryItem.fromMap(Map<String, dynamic> map) {
    return ItineraryItem(
      id: map['id'],
      tripId: map['tripId'],
      activity: map['activity'],
      date: map['date'],
      time: map['time'],
      notes: map['notes'] ?? '',
      sortOrder: map['sortOrder'] ?? 0,
    );
  }

  /// Placeholder row that only carries the activity name.
  static const placeholderTime = '00:00 AM';

  bool get isPlaceholder => time == placeholderTime;

  /// Minutes since midnight for a "hh:mm AM" time, for correct sorting.
  /// Sorting the text put "01:00 PM" before "09:00 AM".
  int get minutesOfDay => parseMinutes(time);

  static int parseMinutes(String value) {
    final match =
        RegExp(r'^\s*(\d{1,2}):(\d{2})\s*([AaPp][Mm])\s*$').firstMatch(value);
    if (match == null) return -1;
    var hour = int.parse(match.group(1)!) % 12;
    if (match.group(3)!.toUpperCase() == 'PM') hour += 12;
    return hour * 60 + int.parse(match.group(2)!);
  }

  ItineraryItem copyWith({
    int? id,
    int? tripId,
    String? activity,
    String? date,
    String? time,
    String? notes,
    int? sortOrder,
  }) {
    return ItineraryItem(
      id: id ?? this.id,
      tripId: tripId ?? this.tripId,
      activity: activity ?? this.activity,
      date: date ?? this.date,
      time: time ?? this.time,
      notes: notes ?? this.notes,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }
}
