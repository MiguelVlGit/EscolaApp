import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const weekdayNames = {
  1: 'Segunda-feira',
  2: 'Terça-feira',
  3: 'Quarta-feira',
  4: 'Quinta-feira',
  5: 'Sexta-feira',
  6: 'Sábado',
  7: 'Domingo',
};

const weekdayShortNames = {
  1: 'Seg',
  2: 'Ter',
  3: 'Qua',
  4: 'Qui',
  5: 'Sex',
  6: 'Sáb',
  7: 'Dom',
};

/// Accepts the API's `HH:mm:ss`.
TimeOfDay parseApiTime(String value) {
  final parts = value.split(':');
  return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
}

String formatApiTime(TimeOfDay time) => '${formatTime(time)}:00';

String formatTime(TimeOfDay time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String formatApiDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

bool isSameDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

/// The Monday of [date]'s week.
DateTime startOfWeek(DateTime date) {
  return DateTime(date.year, date.month, date.day - (date.weekday - 1));
}

/// 1.5 -> `1h30`, 2 -> `2h`, 0.75 -> `45min`.
String formatHours(double hours) {
  final totalMinutes = (hours.abs() * 60).round();
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  if (totalMinutes == 0) return '0h';
  if (h == 0) return '${m}min';
  if (m == 0) return '${h}h';
  return '${h}h${m.toString().padLeft(2, '0')}';
}

/// Parses what people type for a duration: `2`, `1,5`, `1.5`, `1:30`, `1h30`,
/// `2h` or `45min`. Returns null when it can't be understood.
double? parseHours(String input) {
  final text = input.trim().toLowerCase().replaceAll(' ', '');
  if (text.isEmpty) return null;

  final minutesOnly = RegExp(r'^(\d+)min$').firstMatch(text);
  if (minutesOnly != null) return int.parse(minutesOnly[1]!) / 60;

  final hoursAndMinutes = RegExp(r'^(\d+)[h:](\d{1,2})?(?:min)?$')
      .firstMatch(text);
  if (hoursAndMinutes != null) {
    final minutes = int.parse(hoursAndMinutes[2] ?? '0');
    if (minutes >= 60) return null;
    return int.parse(hoursAndMinutes[1]!) + minutes / 60;
  }

  return double.tryParse(text.replaceAll(',', '.'));
}
