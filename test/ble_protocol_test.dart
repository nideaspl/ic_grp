import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/ble_protocol.dart';

void main() {
  test('decodes source time, photodiode voltages, and intensity', () {
    final data = ByteData(PpgBleMeasurement.packetLength)
      ..setUint32(0, 0x12345678, Endian.little)
      ..setFloat32(4, 123.5, Endian.little)
      ..setFloat32(8, 0.31, Endian.little)
      ..setFloat32(12, 0.42, Endian.little)
      ..setFloat32(16, 0.875, Endian.little);

    final measurement = PpgBleMeasurement.fromPacket(data.buffer.asUint8List());

    expect(measurement.sequence, 0x12345678);
    expect(measurement.sourceElapsedSeconds, 123.5);
    expect(measurement.pd0Volts, closeTo(0.31, 0.00001));
    expect(measurement.pd1Volts, closeTo(0.42, 0.00001));
    expect(measurement.normalizedIntensity, closeTo(0.875, 0.00001));
  });

  test('allows unavailable photodiode voltages', () {
    final data = ByteData(PpgBleMeasurement.packetLength)
      ..setUint32(0, 1, Endian.little)
      ..setFloat32(4, double.nan, Endian.little)
      ..setFloat32(8, double.nan, Endian.little)
      ..setFloat32(12, double.nan, Endian.little)
      ..setFloat32(16, 0.00123, Endian.little);
    final measurement = PpgBleMeasurement.fromPacket(data.buffer.asUint8List());

    expect(measurement.pd0Volts, isNull);
    expect(measurement.pd1Volts, isNull);
    expect(measurement.sourceElapsedSeconds, isNull);
    expect(measurement.normalizedIntensity, closeTo(0.00123, 0.000001));
  });

  test('rejects invalid packet sizes and infinite or non-finite readings', () {
    expect(
      () => PpgBleMeasurement.fromPacket(List.filled(19, 0)),
      throwsFormatException,
    );

    final infiniteVoltage = ByteData(PpgBleMeasurement.packetLength)
      ..setUint32(0, 1, Endian.little)
      ..setFloat32(4, double.nan, Endian.little)
      ..setFloat32(8, double.infinity, Endian.little)
      ..setFloat32(12, 0.2, Endian.little)
      ..setFloat32(16, 0.5, Endian.little);
    expect(
      () => PpgBleMeasurement.fromPacket(infiniteVoltage.buffer.asUint8List()),
      throwsFormatException,
    );

    final nonFiniteIntensity = ByteData(PpgBleMeasurement.packetLength)
      ..setUint32(0, 1, Endian.little)
      ..setFloat32(4, double.nan, Endian.little)
      ..setFloat32(8, 0.2, Endian.little)
      ..setFloat32(12, 0.4, Endian.little)
      ..setFloat32(16, double.nan, Endian.little);
    expect(
      () =>
          PpgBleMeasurement.fromPacket(nonFiniteIntensity.buffer.asUint8List()),
      throwsFormatException,
    );

    final infiniteSourceTime = ByteData(PpgBleMeasurement.packetLength)
      ..setUint32(0, 1, Endian.little)
      ..setFloat32(4, double.infinity, Endian.little)
      ..setFloat32(8, 0.2, Endian.little)
      ..setFloat32(12, 0.4, Endian.little)
      ..setFloat32(16, 0.5, Endian.little);
    expect(
      () =>
          PpgBleMeasurement.fromPacket(infiniteSourceTime.buffer.asUint8List()),
      throwsFormatException,
    );
  });

  test('decodes pulse sequence, heart rate, IR and red counts', () {
    final data = ByteData(PulseBleReading.packetLength)
      ..setUint32(0, 42, Endian.little)
      ..setFloat32(4, 72.5, Endian.little)
      ..setUint32(8, 123456, Endian.little)
      ..setUint32(12, 98765, Endian.little);

    final reading = PulseBleReading.fromPacket(data.buffer.asUint8List());

    expect(reading.sequence, 42);
    expect(reading.heartRateBpm, closeTo(72.5, 0.0001));
    expect(reading.irCounts, 123456);
    expect(reading.redCounts, 98765);
    expect(reading.fingerDetected, isTrue);
  });

  test('treats a NaN heart rate as no finger on the sensor', () {
    final data = ByteData(PulseBleReading.packetLength)
      ..setUint32(0, 1, Endian.little)
      ..setFloat32(4, double.nan, Endian.little)
      ..setUint32(8, 1200, Endian.little)
      ..setUint32(12, 900, Endian.little);

    final reading = PulseBleReading.fromPacket(data.buffer.asUint8List());

    expect(reading.heartRateBpm, isNull);
    expect(reading.fingerDetected, isFalse);
    expect(reading.irCounts, 1200);
  });

  test('rejects pulse packets of the wrong size or with a bad heart rate', () {
    expect(
      () => PulseBleReading.fromPacket(List.filled(20, 0)),
      throwsFormatException,
    );

    for (final badRate in [double.infinity, -1.0]) {
      final data = ByteData(PulseBleReading.packetLength)
        ..setFloat32(4, badRate, Endian.little);
      expect(
        () => PulseBleReading.fromPacket(data.buffer.asUint8List()),
        throwsFormatException,
      );
    }
  });
}
