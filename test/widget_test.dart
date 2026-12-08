import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('peak time and AUC use source minutes through the first peak', () {
    final start = DateTime.utc(2026, 1, 1);
    final points = [
      DataPoint(timestamp: start, sourceElapsedSeconds: 12, value: 0),
      DataPoint(
        timestamp: start.add(const Duration(seconds: 3)),
        sourceElapsedSeconds: 72,
        value: 2,
      ),
      DataPoint(
        timestamp: start.add(const Duration(seconds: 6)),
        sourceElapsedSeconds: 132,
        value: 4,
      ),
      DataPoint(
        timestamp: start.add(const Duration(seconds: 9)),
        sourceElapsedSeconds: 192,
        value: 3,
      ),
    ];

    final metrics = calculateRecordingMetrics(points)!;

    expect(metrics.peakIndex, 2);
    expect(metrics.peakTimeMinutes, 2);
    expect(metrics.peakIntensity, 4);
    expect(metrics.aucToPeakIntensityMinutes, 4);

    final recording = Recording(
      startedAt: start,
      endedAt: start.add(const Duration(seconds: 3)),
      points: points,
      events: const [],
      peakTimeMinutes: metrics.peakTimeMinutes,
      peakIntensity: metrics.peakIntensity,
      aucToPeakIntensityMinutes: metrics.aucToPeakIntensityMinutes,
    );
    final restored = Recording.fromJson(recording.toJson());
    expect(restored.peakTimeMinutes, 2);
    expect(restored.peakIntensity, 4);
    expect(restored.aucToPeakIntensityMinutes, 4);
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

  test('pulse samples survive saving, and older recordings still load', () {
    final start = DateTime.utc(2026, 1, 1);
    final recording = Recording(
      startedAt: start,
      endedAt: start.add(const Duration(seconds: 3)),
      points: const [],
      events: const [],
      pulseSamples: [
        PulseSample(
          timestamp: start,
          heartRateBpm: null,
          irCounts: 1000,
          redCounts: 800,
        ),
        PulseSample(
          timestamp: start.add(const Duration(seconds: 1)),
          heartRateBpm: 70,
          irCounts: 120000,
          redCounts: 90000,
        ),
      ],
    );

    final restored = Recording.fromJson(
      jsonDecode(jsonEncode(recording.toJson())) as Map<String, dynamic>,
    );
    expect(restored.pulseSamples, hasLength(2));
    expect(restored.pulseSamples.first.fingerDetected, isFalse);
    expect(restored.pulseSamples.last.heartRateBpm, 70);
    expect(restored.pulseSamples.last.irCounts, 120000);

    final legacy = recording.toJson()..remove('pulseSamples');
    expect(Recording.fromJson(legacy).pulseSamples, isEmpty);
  });

  test('heart-rate summary skips readings without a heart rate', () {
    final start = DateTime.utc(2026, 1, 1);
    PulseSample sample(int second, double? bpm) => PulseSample(
      timestamp: start.add(Duration(seconds: second)),
      heartRateBpm: bpm,
      irCounts: 100000,
      redCounts: 80000,
    );

    expect(summarizeHeartRate([sample(0, null), sample(1, 0)]), isNull);

    final summary = summarizeHeartRate([
      sample(0, null),
      sample(1, 0),
      sample(2, 60),
      sample(3, 80),
    ])!;
    expect(summary.averageBpm, 70);
    expect(summary.minBpm, 60);
    expect(summary.maxBpm, 80);
  });

  testWidgets('a pulse-only recording opens with its heart-rate summary', (
    tester,
  ) async {
    final start = DateTime.utc(2026, 1, 1);
    final recording = Recording(
      startedAt: start,
      endedAt: start.add(const Duration(seconds: 2)),
      points: const [],
      events: const [],
      pulseSamples: [
        for (var second = 0; second < 3; second++)
          PulseSample(
            timestamp: start.add(Duration(seconds: second)),
            heartRateBpm: 60.0 + second * 10,
            irCounts: 100000,
            redCounts: 80000,
          ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: RecordingPreviewPage(recording: recording)),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Heart rate'), findsOneWidget);
    expect(find.text('70 bpm'), findsOneWidget);
    expect(find.text('60–80 bpm'), findsOneWidget);
  });
}
