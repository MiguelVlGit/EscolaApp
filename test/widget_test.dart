import 'dart:convert';

import 'package:escola_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// A small in-memory stand-in for the API, answering in its JSON shapes.
class FakeApi {
  final slots = <Map<String, dynamic>>[];
  final records = <Map<String, dynamic>>[];
  bool rejectToken = false;
  bool inactiveUser = false;
  int _nextId = 1;

  late final client = MockClient((request) async {
    final path = request.url.path;

    if (path == '/users/login') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['password'] != 'certa') return _json({'detail': 'no'}, 401);
      return _json({
        'access_token': 'tok',
        'token_type': 'bearer',
        'user': {
          'id': 'user-1',
          'role_id': 'role-1',
          'registration': '123',
          'name': 'Ana',
          'period': 'Manhã',
          'workload': 30,
          'status': !inactiveUser,
        },
      });
    }

    if (rejectToken || request.headers['Authorization'] != 'Bearer tok') {
      return _json({'detail': 'Token expired'}, 401);
    }

    if (path == '/classes/') {
      return _json([
        {'id': 'class-1', 'name': 'Turma João'},
      ]);
    }
    if (path.startsWith('/fixed-availability/')) {
      return _json(slots);
    }
    if (path == '/attendance-records/' && request.method == 'POST') {
      final record = {
        ...jsonDecode(request.body) as Map<String, dynamic>,
        'id': 'rec-${_nextId++}',
      };
      records.add(record);
      return _json(record);
    }
    if (path == '/attendance-records/') {
      return _json(records);
    }
    return _json({'detail': 'not found'}, 404);
  });

  void addSlotToday({
    String start = '08:00:00',
    String end = '10:00:00',
  }) {
    slots.add({
      'id': 'slot-1',
      'user_id': 'user-1',
      'class_id': 'class-1',
      'weekday': DateTime.now().weekday,
      'start_time': start,
      'end_time': end,
      'observation': 'Sala 2',
      'is_fixed': true,
    });
  }

  http.Response _json(Object body, [int status = 200]) {
    return http.Response.bytes(utf8.encode(jsonEncode(body)), status);
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  Future<void> logIn(WidgetTester tester, FakeApi api, {String? password}) async {
    await tester.pumpWidget(MyApp(httpClient: api.client));
    await tester.enterText(find.byType(TextFormField).at(0), '123');
    await tester.enterText(find.byType(TextFormField).at(1), password ?? 'certa');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
  }

  testWidgets('wrong password stays on the login with a message',
      (tester) async {
    await logIn(tester, FakeApi(), password: 'errada');

    expect(find.text('Matrícula ou senha inválidos.'), findsOneWidget);
    expect(find.text('Minha agenda'), findsNothing);
  });

  testWidgets('inactive account is refused at login', (tester) async {
    await logIn(tester, FakeApi()..inactiveUser = true);

    expect(
      find.text('Sua conta está inativa. Procure a coordenação.'),
      findsOneWidget,
    );
  });

  testWidgets('login opens the day with its slots', (tester) async {
    await logIn(tester, FakeApi()..addSlotToday());

    expect(find.text('Minha agenda'), findsOneWidget);
    expect(find.text('Turma João'), findsOneWidget);
    expect(find.text('Sala 2'), findsOneWidget);
    expect(find.text('2h previstas'), findsOneWidget);
  });

  testWidgets('a day without slots says so', (tester) async {
    await logIn(tester, FakeApi());

    expect(find.textContaining('Nenhum horário para'), findsOneWidget);
  });

  testWidgets('logging an absence from a slot prefills it and reaches both tabs',
      (tester) async {
    final api = FakeApi()..addSlotToday();
    await logIn(tester, api);

    await tester.tap(find.text('Turma João'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lançar falta neste horário'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, '2h'), findsOneWidget);

    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    final saved = api.records.single;
    expect(saved['type'], 'ABSENCE');
    expect(saved['hours'], 2);
    expect(saved['user_id'], 'user-1');
    expect(saved['date'], DateFormat('yyyy-MM-dd').format(DateTime.now()));
    expect(saved['notes'], 'Turma João, 08:00 às 10:00');

    expect(find.text('Lançamentos do dia'), findsOneWidget);

    await tester.tap(find.text('Lançamentos').last);
    await tester.pumpAndSettle();

    expect(find.text('−2h'), findsWidgets);
  });

  testWidgets('hours are validated before saving', (tester) async {
    final api = FakeApi();
    await logIn(tester, api);

    await tester.tap(find.byTooltip('Adicionar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lançar hora extra'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Informe as horas'), findsOneWidget);
    expect(api.records, isEmpty);
  });

  testWidgets('an expired token returns to the login', (tester) async {
    final api = FakeApi()..addSlotToday();
    await logIn(tester, api);

    api.rejectToken = true;
    await tester.fling(find.text('Turma João'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Sua sessão expirou. Entre novamente.'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
  });
}
