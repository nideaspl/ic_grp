import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('fluorescence samples play each minute as one second', (
    tester,
  ) async {
    await tester.pumpWidget(const FieldNotesApp());
    await tester.pumpAndSettle();
    expect(find.text('No recordings yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('start-recording')));
    await tester.pumpAndSettle();
    expect(find.text('Sample 1 of 180'), findsOneWidget);
    expect(find.text('0.00012'), findsOneWidget);
    expect(find.byKey(const Key('increment')), findsNothing);
    expect(find.byKey(const Key('decrement')), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Sample 3 of 180'), findsOneWidget);
    expect(find.text('0.00011'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('add-event')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-event')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('event-text')),
      'Observed a change',
    );
    await tester.tap(find.byKey(const Key('confirm-event')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('stop-recording')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stop-recording')));
    await tester.pumpAndSettle();
    final savedSummary = find.textContaining('data points · 1 events');
    expect(savedSummary, findsOneWidget);

    final preferences = await SharedPreferences.getInstance();
    final stored =
        jsonDecode(preferences.getString('recordings')!) as List<dynamic>;
    final record = stored.single as Map<String, dynamic>;
    final points = record['points'] as List<dynamic>;
    final events = record['events'] as List<dynamic>;
    expect(points.length, greaterThanOrEqualTo(3));
    expect(events, hasLength(1));
    expect((points[0] as Map<String, dynamic>)['value'], 0.00012);
    expect((points[2] as Map<String, dynamic>)['value'], 0.00011);
    expect(
      (points[2] as Map<String, dynamic>)['sourceElapsedSeconds'],
      closeTo(120.02035, 0.001),
    );
    expect(record['eventTimeScale'], 60);
    expect((record['startedAt'] as String), endsWith('Z'));
    expect((points.first as Map<String, dynamic>)['timestamp'], endsWith('Z'));
    expect((points[2] as Map<String, dynamic>)['timestamp'], endsWith('Z'));
    expect((events.single as Map<String, dynamic>)['timestamp'], endsWith('Z'));

    await tester.tap(savedSummary);
    await tester.pumpAndSettle();
    expect(find.text('Key events'), findsOneWidget);
    expect(find.text('Observed a change'), findsWidgets);
    expect(find.textContaining('UTC'), findsWidgets);
  });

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
            {'timestamp': now.toIso8601String(), 'value': 0},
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
