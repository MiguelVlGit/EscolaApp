import 'package:flutter/material.dart';

import '../utils/formatters.dart';

/// A recurring weekly slot (`fixed_availability` in the API).
class ScheduleSlot {
  final String id;
  final String userId;
  final String classId;

  /// 1 = Monday ... 7 = Sunday, the same as [DateTime.weekday].
  final int weekday;
  final TimeOfDay start;
  final TimeOfDay end;
  final String? observation;

  /// Non-fixed slots are the ones the web grid's "limpar" action removes.
  final bool isFixed;

  const ScheduleSlot({
    required this.id,
    required this.userId,
    required this.classId,
    required this.weekday,
    required this.start,
    required this.end,
    required this.isFixed,
    this.observation,
  });

  factory ScheduleSlot.fromJson(Map<String, dynamic> json) {
    return ScheduleSlot(
      id: json['id'].toString(),
      userId: json['user_id'].toString(),
      classId: json['class_id'].toString(),
      weekday: json['weekday'] as int,
      start: parseApiTime(json['start_time'] as String),
      end: parseApiTime(json['end_time'] as String),
      observation: json['observation'] as String?,
      isFixed: json['is_fixed'] == true,
    );
  }

  int get startMinutes => start.hour * 60 + start.minute;
  int get endMinutes => end.hour * 60 + end.minute;
  double get hours => (endMinutes - startMinutes) / 60;
}
