import 'dart:typed_data';

import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

const ppgBleDeviceName = 'NanoESP32';
const ppgBleServiceUuid = '7d2a0001-9c31-4f41-9b7c-5f37d10a1000';
const ppgBleMeasurementUuid = '7d2a0002-9c31-4f41-9b7c-5f37d10a1000';

/// Pulse (PPG) readings from the MAX30101. Only the real sensor firmware
/// provides this characteristic; the replay sketch does not.
const ppgBlePulseUuid = '7d2a0003-9c31-4f41-9b7c-5f37d10a1000';

final ppgBleServiceId = Uuid.parse(ppgBleServiceUuid);
final ppgBleMeasurementId = Uuid.parse(ppgBleMeasurementUuid);
final ppgBlePulseId = Uuid.parse(ppgBlePulseUuid);

class PpgBleMeasurement {
  const PpgBleMeasurement({
    required this.sequence,
    required this.sourceElapsedSeconds,
    required this.pd0Volts,
    required this.pd1Volts,
    required this.normalizedIntensity,
  });

  static const packetLength = 20;

  final int sequence;
  final double? sourceElapsedSeconds;
  final double? pd0Volts;
  final double? pd1Volts;
  final double normalizedIntensity;

  factory PpgBleMeasurement.fromPacket(List<int> packet) {
    if (packet.length != packetLength) {
      throw FormatException(
        'Expected a $packetLength-byte PPG packet, received ${packet.length}.',
      );
    }

    final bytes = Uint8List.fromList(packet);
    final data = ByteData.sublistView(bytes);
    final sourceElapsedSeconds = data.getFloat32(4, Endian.little);
    final pd0Volts = data.getFloat32(8, Endian.little);
    final pd1Volts = data.getFloat32(12, Endian.little);
    final normalizedIntensity = data.getFloat32(16, Endian.little);
    if ((!sourceElapsedSeconds.isFinite && !sourceElapsedSeconds.isNaN) ||
        (!pd0Volts.isFinite && !pd0Volts.isNaN) ||
        (!pd1Volts.isFinite && !pd1Volts.isNaN) ||
        !normalizedIntensity.isFinite) {
      throw const FormatException('PPG packet contains an invalid value.');
    }

    return PpgBleMeasurement(
      sequence: data.getUint32(0, Endian.little),
      sourceElapsedSeconds: sourceElapsedSeconds.isNaN
          ? null
          : sourceElapsedSeconds,
      pd0Volts: pd0Volts.isNaN ? null : pd0Volts,
      pd1Volts: pd1Volts.isNaN ? null : pd1Volts,
      normalizedIntensity: normalizedIntensity,
    );
  }
}

/// One pulse-sensor notification: `uint32` sequence number, `float32` heart
/// rate in bpm (NaN when no finger is on the sensor), then `uint32` IR and
/// `uint32` red raw counts, all little-endian.
class PulseBleReading {
  const PulseBleReading({
    required this.sequence,
    required this.heartRateBpm,
    required this.irCounts,
    required this.redCounts,
  });

  static const packetLength = 16;

  final int sequence;

  /// Null when no finger is detected. Zero while the sensor is still counting
  /// the first beats.
  final double? heartRateBpm;
  final int irCounts;
  final int redCounts;

  bool get fingerDetected => heartRateBpm != null;

  factory PulseBleReading.fromPacket(List<int> packet) {
    if (packet.length != packetLength) {
      throw FormatException(
        'Expected a $packetLength-byte pulse packet, received ${packet.length}.',
      );
    }

    final data = ByteData.sublistView(Uint8List.fromList(packet));
    final heartRate = data.getFloat32(4, Endian.little);
    if (!heartRate.isNaN && (!heartRate.isFinite || heartRate < 0)) {
      throw const FormatException(
        'Pulse packet contains an invalid heart rate.',
      );
    }

    return PulseBleReading(
      sequence: data.getUint32(0, Endian.little),
      heartRateBpm: heartRate.isNaN ? null : heartRate,
      irCounts: data.getUint32(8, Endian.little),
      redCounts: data.getUint32(12, Endian.little),
    );
  }
}
