import 'package:flutter/material.dart';

import '../api/agenda_api.dart';
import '../api/api_exception.dart';
import '../models/attendance_record.dart';
import '../models/schedule_slot.dart';
import '../models/school_class.dart';
import '../utils/formatters.dart';

/// Agenda data for the logged-in user, who can only see and change their own
/// slots and records. The API doesn't enforce this, so the rule lives here:
/// lists drop anything owned by someone else, and every change checks the
/// owner first. Listeners are notified after every change, which keeps the
/// agenda and the entries tabs in step.
class AgendaService extends ChangeNotifier {
  final AgendaApi _api;
  final String userId;

  AgendaService(this._api, {required this.userId});

  /// Makes the screens reload, e.g. after a notification that someone else
  /// changed this agenda.
  void refresh() => notifyListeners();

  Future<List<SchoolClass>> getClasses() async {
    final data = await _api.getClasses();
    final classes = data
        .map((json) => SchoolClass.fromJson(json as Map<String, dynamic>))
        .toList();
    classes.sort((a, b) => a.name.compareTo(b.name));
    return classes;
  }

  Future<List<ScheduleSlot>> getSlots() async {
    final data = await _api.getSlots(userId);
    final slots = data
        .map((json) => ScheduleSlot.fromJson(json as Map<String, dynamic>))
        .where((slot) => slot.userId == userId)
        .toList();
    slots.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return slots;
  }

  Future<void> saveSlot({
    ScheduleSlot? original,
    required String classId,
    required int weekday,
    required TimeOfDay start,
    required TimeOfDay end,
    required bool isFixed,
    String? observation,
  }) async {
    if (original != null) _checkOwner(original.userId);
    final body = {
      'class_id': classId,
      'weekday': weekday,
      'start_time': formatApiTime(start),
      'end_time': formatApiTime(end),
      'observation': observation,
      'is_fixed': isFixed,
    };
    if (original == null) {
      await _api.createSlot({...body, 'user_id': userId});
    } else {
      await _api.updateSlot(original.id, body);
    }
    notifyListeners();
  }

  Future<void> deleteSlot(ScheduleSlot slot) async {
    _checkOwner(slot.userId);
    await _api.deleteSlot(slot.id);
    notifyListeners();
  }

  /// Records in the inclusive range, oldest first.
  Future<List<AttendanceRecord>> getRecords(DateTime from, DateTime to) async {
    final data = await _api.getRecords(
      userId: userId,
      from: formatApiDate(from),
      to: formatApiDate(to),
    );
    final records = data
        .map((json) => AttendanceRecord.fromJson(json as Map<String, dynamic>))
        .where((record) => record.userId == userId)
        .toList();
    records.sort((a, b) => a.date.compareTo(b.date));
    return records;
  }

  Future<void> createRecord({
    required DateTime date,
    required AttendanceType type,
    required double hours,
    String? notes,
  }) async {
    await _api.createRecord(_recordBody(date, type, hours, notes));
    notifyListeners();
  }

  Future<void> updateRecord(
    AttendanceRecord original, {
    required DateTime date,
    required AttendanceType type,
    required double hours,
    String? notes,
  }) async {
    _checkOwner(original.userId);
    if (isSameDay(original.date, date)) {
      await _api.updateRecord(original.id, {
        'type': type.apiValue,
        'hours': hours,
        'notes': notes,
      });
    } else {
      await _moveRecord(original.id, _recordBody(date, type, hours, notes));
    }
    notifyListeners();
  }

  Future<void> deleteRecord(AttendanceRecord record) async {
    _checkOwner(record.userId);
    await _api.deleteRecord(record.id);
    notifyListeners();
  }

  void _checkOwner(String ownerId) {
    if (ownerId != userId) {
      throw const ApiException('Você só pode alterar os seus próprios dados.');
    }
  }

  /// PUT /attendance-records can't change the date: the API's update schema
  /// types `date` as null and answers 422. So a new date means a new record,
  /// created before the old one is removed so a failure can't lose the entry.
  Future<void> _moveRecord(String id, Map<String, dynamic> body) async {
    await _api.createRecord(body);
    try {
      await _api.deleteRecord(id);
    } on SessionExpiredException {
      rethrow;
    } on ApiException {
      notifyListeners();
      throw const ApiException(
        'O lançamento foi salvo na nova data, mas o da data antiga não pôde '
        'ser removido. Exclua-o manualmente.',
      );
    }
  }

  Map<String, dynamic> _recordBody(
    DateTime date,
    AttendanceType type,
    double hours,
    String? notes,
  ) {
    return {
      'user_id': userId,
      'date': formatApiDate(date),
      'type': type.apiValue,
      'hours': hours,
      'notes': notes,
    };
  }
}
