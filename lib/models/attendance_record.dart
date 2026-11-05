enum AttendanceType {
  overtime('OVERTIME', 'Hora extra'),
  absence('ABSENCE', 'Falta');

  final String apiValue;
  final String label;

  const AttendanceType(this.apiValue, this.label);

  static AttendanceType fromApi(String value) {
    return values.firstWhere((type) => type.apiValue == value);
  }
}

class AttendanceRecord {
  final String id;
  final String userId;
  final DateTime date;
  final AttendanceType type;

  /// Nullable in the API. Records without hours count as zero in the totals.
  final double? hours;
  final String? notes;

  const AttendanceRecord({
    required this.id,
    required this.userId,
    required this.date,
    required this.type,
    this.hours,
    this.notes,
  });

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    return AttendanceRecord(
      id: json['id'].toString(),
      userId: json['user_id'].toString(),
      // A date with no time part parses as local midnight.
      date: DateTime.parse(json['date'] as String),
      type: AttendanceType.fromApi(json['type'] as String),
      hours: (json['hours'] as num?)?.toDouble(),
      notes: json['notes'] as String?,
    );
  }
}
