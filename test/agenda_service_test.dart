import 'dart:convert';

import 'package:escola_app/api/agenda_api.dart';
import 'package:escola_app/api/api_client.dart';
import 'package:escola_app/api/api_exception.dart';
import 'package:escola_app/models/attendance_record.dart';
import 'package:escola_app/models/schedule_slot.dart';
import 'package:escola_app/services/agenda_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<http.Request> requests;
  late Map<String, http.Response> overrides;
  late ApiClient client;
  late AgendaService agenda;

  final original = AttendanceRecord(
    id: 'rec-1',
    userId: 'user-1',
    date: DateTime(2026, 11, 4),
    type: AttendanceType.overtime,
    hours: 2,
  );

  setUp(() {
    requests = [];
    overrides = {};
    client = ApiClient(
      httpClient: MockClient((request) async {
        requests.add(request);
        return overrides[request.method] ?? http.Response('{}', 200);
      }),
    )..token = 'tok';
    agenda = AgendaService(AgendaApi(client), userId: 'user-1');
  });

  group('only the logged-in user data', () {
    final otherRecord = AttendanceRecord(
      id: 'rec-2',
      userId: 'user-2',
      date: DateTime(2026, 11, 4),
      type: AttendanceType.overtime,
      hours: 2,
    );
    const otherSlot = ScheduleSlot(
      id: 'slot-2',
      userId: 'user-2',
      classId: 'class-1',
      weekday: 1,
      start: TimeOfDay(hour: 8, minute: 0),
      end: TimeOfDay(hour: 9, minute: 0),
      isFixed: true,
    );

    Map<String, dynamic> slotJson(String id, String owner) => {
          'id': id,
          'user_id': owner,
          'class_id': 'class-1',
          'weekday': 1,
          'start_time': '08:00:00',
          'end_time': '09:00:00',
          'is_fixed': true,
        };

    Map<String, dynamic> recordJson(String id, String owner) => {
          'id': id,
          'user_id': owner,
          'date': '2026-11-04',
          'type': 'OVERTIME',
          'hours': 1,
        };

    test('lists ignore what belongs to someone else', () async {
      overrides['GET'] = http.Response(
        jsonEncode([slotJson('a', 'user-1'), slotJson('b', 'user-2')]),
        200,
      );
      expect((await agenda.getSlots()).map((s) => s.id), ['a']);

      overrides['GET'] = http.Response(
        jsonEncode([recordJson('c', 'user-2'), recordJson('d', 'user-1')]),
        200,
      );
      final records = await agenda.getRecords(
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 30),
      );
      expect(records.map((r) => r.id), ['d']);
    });

    test('changes to data of someone else never reach the API', () async {
      final refused = throwsA(isA<ApiException>());

      await expectLater(agenda.deleteSlot(otherSlot), refused);
      await expectLater(
        agenda.saveSlot(
          original: otherSlot,
          classId: 'class-1',
          weekday: 1,
          start: otherSlot.start,
          end: otherSlot.end,
          isFixed: true,
        ),
        refused,
      );
      await expectLater(agenda.deleteRecord(otherRecord), refused);
      await expectLater(
        agenda.updateRecord(
          otherRecord,
          date: otherRecord.date,
          type: otherRecord.type,
          hours: 1,
        ),
        refused,
      );

      expect(requests, isEmpty);
    });

    test('new and adjusted slots stay with the logged-in user', () async {
      await agenda.saveSlot(
        classId: 'class-1',
        weekday: 1,
        start: otherSlot.start,
        end: otherSlot.end,
        isFixed: true,
      );
      final created = jsonDecode(requests.last.body) as Map<String, dynamic>;
      expect(created['user_id'], 'user-1');

      await agenda.saveSlot(
        original: ScheduleSlot.fromJson(slotJson('a', 'user-1')),
        classId: 'class-1',
        weekday: 2,
        start: otherSlot.start,
        end: otherSlot.end,
        isFixed: true,
      );
      final updated = jsonDecode(requests.last.body) as Map<String, dynamic>;
      expect(updated.containsKey('user_id'), isFalse);
    });
  });

  test('sends the bearer token and filters by user', () async {
    overrides['GET'] = http.Response('[]', 200);

    await agenda.getSlots();

    expect(requests.single.headers['Authorization'], 'Bearer tok');
    expect(requests.single.url.path, '/fixed-availability/');
    expect(requests.single.url.queryParameters['user_id'], 'user-1');
  });

  test('decodes accented names from JSON without a charset', () async {
    overrides['GET'] = http.Response.bytes(
      utf8.encode('[{"id":"1","name":"Turma João"}]'),
      200,
      headers: {'content-type': 'application/json'},
    );

    final classes = await agenda.getClasses();

    expect(classes.single.name, 'Turma João');
  });

  test('editing without changing the date updates in place, without date',
      () async {
    await agenda.updateRecord(
      original,
      date: DateTime(2026, 11, 4),
      type: AttendanceType.absence,
      hours: 1,
    );

    expect(requests.single.method, 'PUT');
    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(body.containsKey('date'), isFalse);
    expect(body['type'], 'ABSENCE');
  });

  test('changing the date creates the new record, then deletes the old',
      () async {
    await agenda.updateRecord(
      original,
      date: DateTime(2026, 11, 5),
      type: AttendanceType.overtime,
      hours: 2,
    );

    expect(requests.map((r) => r.method), ['POST', 'DELETE']);
    final body = jsonDecode(requests.first.body) as Map<String, dynamic>;
    expect(body['date'], '2026-11-05');
    expect(requests.last.url.path, '/attendance-records/rec-1');
  });

  test('a failed create while moving keeps the old record', () async {
    overrides['POST'] = http.Response('{}', 500);

    await expectLater(
      agenda.updateRecord(
        original,
        date: DateTime(2026, 11, 5),
        type: AttendanceType.overtime,
        hours: 2,
      ),
      throwsA(isA<ApiException>()),
    );

    expect(requests.map((r) => r.method), ['POST']);
  });

  test('401 reports the expired session', () async {
    var expired = false;
    client.onSessionExpired = () => expired = true;
    overrides['GET'] = http.Response('{"detail":"Token expired"}', 401);

    await expectLater(
      agenda.getClasses(),
      throwsA(isA<SessionExpiredException>()),
    );

    expect(expired, isTrue);
  });

  test('notifies listeners after a change', () async {
    var notified = 0;
    agenda.addListener(() => notified++);

    await agenda.deleteRecord(original);

    expect(notified, 1);
  });
}
