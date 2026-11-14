import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('saved recordings can be selected for JSON or CSV export', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    SharedPreferences.setMockInitialValues({
      'recordings': jsonEncode([
        {
          'startedAt': now.toIso8601String(),
          'endedAt': now.toIso8601String(),
          'points': [
            {
              'timestamp': now.toIso8601String(),
              'value': 0.125,
              'pd0Volts': 0.3,
              'pd1Volts': 0.4,
            },
          ],
          'events': [],
        },
      ]),
    });

    await tester.pumpWidget(const FieldNotesApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share-recording')), findsOneWidget);

    await tester.tap(find.byKey(const Key('share-recording')));
    await tester.pumpAndSettle();
    expect(find.text('JSON'), findsOneWidget);
    expect(find.text('CSV'), findsOneWidget);
  });
}
