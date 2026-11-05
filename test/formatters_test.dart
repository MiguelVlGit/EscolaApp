import 'package:escola_app/utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseHours', () {
    test('accepts the formats people type', () {
      expect(parseHours('2'), 2);
      expect(parseHours('1,5'), 1.5);
      expect(parseHours('1.5'), 1.5);
      expect(parseHours('1:30'), 1.5);
      expect(parseHours('1h30'), 1.5);
      expect(parseHours(' 1H 30 '), 1.5);
      expect(parseHours('2h'), 2);
      expect(parseHours('45min'), 0.75);
    });

    test('rejects what it cannot understand', () {
      expect(parseHours(''), isNull);
      expect(parseHours('abc'), isNull);
      expect(parseHours('1h75'), isNull);
    });

    test('reads back everything formatHours writes', () {
      for (final hours in [0.25, 0.75, 1.0, 1.5, 2.0, 7.75]) {
        expect(parseHours(formatHours(hours)), hours);
      }
    });
  });

  test('formatHours', () {
    expect(formatHours(0), '0h');
    expect(formatHours(1.5), '1h30');
    expect(formatHours(2), '2h');
    expect(formatHours(0.75), '45min');
    expect(formatHours(1.33), '1h20');
    expect(formatHours(1.999), '2h');
    expect(formatHours(-1.5), '1h30');
  });

  test('API times round-trip', () {
    final time = parseApiTime('07:05:00');
    expect(time, const TimeOfDay(hour: 7, minute: 5));
    expect(formatApiTime(time), '07:05:00');
  });

  test('startOfWeek is the Monday, across a month boundary', () {
    expect(startOfWeek(DateTime(2026, 11, 4)), DateTime(2026, 11, 2));
    expect(startOfWeek(DateTime(2026, 11, 2)), DateTime(2026, 11, 2));
    expect(startOfWeek(DateTime(2026, 11, 1)), DateTime(2026, 10, 26));
  });
}
