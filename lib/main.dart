import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ble_protocol.dart';

void main() => runApp(const FieldNotesApp());

class FieldNotesApp extends StatelessWidget {
  const FieldNotesApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Field Notes',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B62)),
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF5F7F4),
    ),
    home: const HomePage(),
  );
}

class DataPoint {
  const DataPoint({
    required this.timestamp,
    required this.value,
    this.sourceElapsedSeconds,
    this.pd0Volts,
    this.pd1Volts,
  });

  final DateTime timestamp;
  final double value;
  final double? sourceElapsedSeconds;
  final double? pd0Volts;
  final double? pd1Volts;

  Map<String, Object?> toJson() => {
    'timestamp': timestamp.toUtc().toIso8601String(),
    'value': value,
    'sourceElapsedSeconds': sourceElapsedSeconds,
    'pd0Volts': pd0Volts,
    'pd1Volts': pd1Volts,
  };

  factory DataPoint.fromJson(Map<String, dynamic> json) => DataPoint(
    timestamp: DateTime.parse(json['timestamp'] as String).toUtc(),
    value: (json['value'] as num).toDouble(),
    sourceElapsedSeconds: (json['sourceElapsedSeconds'] as num?)?.toDouble(),
    pd0Volts: (json['pd0Volts'] as num?)?.toDouble(),
    pd1Volts: (json['pd1Volts'] as num?)?.toDouble(),
  );
}

double _chartTimeFor(DataPoint point) =>
    point.sourceElapsedSeconds ??
    point.timestamp.millisecondsSinceEpoch.toDouble();

/// A pulse-sensor (PPG) reading saved with a recording, at most one a second.
class PulseSample {
  const PulseSample({
    required this.timestamp,
    required this.heartRateBpm,
    required this.irCounts,
    required this.redCounts,
  });

  final DateTime timestamp;

  /// Null when no finger was on the sensor; 0 while beats were being counted.
  final double? heartRateBpm;
  final int irCounts;
  final int redCounts;

  bool get fingerDetected => heartRateBpm != null;

  /// Heart rate if the sensor had one, otherwise null.
  double? get validHeartRateBpm {
    final bpm = heartRateBpm;
    return bpm != null && bpm > 0 ? bpm : null;
  }

  Map<String, Object?> toJson() => {
    'timestamp': timestamp.toUtc().toIso8601String(),
    'heartRateBpm': heartRateBpm,
    'irCounts': irCounts,
    'redCounts': redCounts,
  };

  factory PulseSample.fromJson(Map<String, dynamic> json) => PulseSample(
    timestamp: DateTime.parse(json['timestamp'] as String).toUtc(),
    heartRateBpm: (json['heartRateBpm'] as num?)?.toDouble(),
    irCounts: (json['irCounts'] as num).toInt(),
    redCounts: (json['redCounts'] as num).toInt(),
  );
}

class HeartRateSummary {
  const HeartRateSummary({
    required this.averageBpm,
    required this.minBpm,
    required this.maxBpm,
  });

  final double averageBpm;
  final double minBpm;
  final double maxBpm;
}

HeartRateSummary? summarizeHeartRate(List<PulseSample> samples) {
  final rates = samples
      .map((sample) => sample.validHeartRateBpm)
      .whereType<double>()
      .toList();
  if (rates.isEmpty) return null;
  return HeartRateSummary(
    averageBpm: rates.reduce((a, b) => a + b) / rates.length,
    minBpm: rates.reduce((a, b) => a < b ? a : b),
    maxBpm: rates.reduce((a, b) => a > b ? a : b),
  );
}

class RecordedEvent {
  const RecordedEvent({required this.timestamp, required this.text});

  final DateTime timestamp;
  final String text;

  Map<String, String> toJson() => {
    'timestamp': timestamp.toUtc().toIso8601String(),
    'text': text,
  };

  factory RecordedEvent.fromJson(Map<String, dynamic> json) => RecordedEvent(
    timestamp: DateTime.parse(json['timestamp'] as String).toUtc(),
    text: json['text'] as String,
  );
}

class Recording {
  const Recording({
    required this.startedAt,
    required this.endedAt,
    required this.points,
    required this.events,
    this.pulseSamples = const [],
    this.eventTimeScale = 1,
    this.peakTimeMinutes,
    this.peakIntensity,
    this.aucToPeakIntensityMinutes,
  });

  final DateTime startedAt;
  final DateTime endedAt;
  final List<DataPoint> points;
  final List<RecordedEvent> events;
  final List<PulseSample> pulseSamples;
  final double eventTimeScale;
  final double? peakTimeMinutes;
  final double? peakIntensity;
  final double? aucToPeakIntensityMinutes;

  String get name {
    final local = startedAt.toLocal();
    final date =
        '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
    return '$date · ${_clockTime(local)}';
  }

  Map<String, Object?> toJson() => {
    'startedAt': startedAt.toUtc().toIso8601String(),
    'endedAt': endedAt.toUtc().toIso8601String(),
    'points': points.map((point) => point.toJson()).toList(),
    'events': events.map((event) => event.toJson()).toList(),
    'pulseSamples': pulseSamples.map((sample) => sample.toJson()).toList(),
    'eventTimeScale': eventTimeScale,
    'peakTimeMinutes': peakTimeMinutes,
    'peakIntensity': peakIntensity,
    'aucToPeakIntensityMinutes': aucToPeakIntensityMinutes,
  };

  factory Recording.fromJson(Map<String, dynamic> json) {
    final points = (json['points'] as List<dynamic>)
        .map((item) => DataPoint.fromJson(item as Map<String, dynamic>))
        .toList();
    final metrics = calculateRecordingMetrics(points);
    return Recording(
      startedAt: DateTime.parse(json['startedAt'] as String).toUtc(),
      endedAt: DateTime.parse(json['endedAt'] as String).toUtc(),
      points: points,
      events: (json['events'] as List<dynamic>)
          .map((item) => RecordedEvent.fromJson(item as Map<String, dynamic>))
          .toList(),
      // Recordings saved before pulse support have no pulseSamples key.
      pulseSamples: ((json['pulseSamples'] as List<dynamic>?) ?? const [])
          .map((item) => PulseSample.fromJson(item as Map<String, dynamic>))
          .toList(),
      eventTimeScale: (json['eventTimeScale'] as num?)?.toDouble() ?? 1,
      peakTimeMinutes:
          metrics?.peakTimeMinutes ??
          (json['peakTimeMinutes'] as num?)?.toDouble() ??
          ((json['peakTimeSeconds'] as num?)?.toDouble() ?? 0) / 60,
      peakIntensity:
          (json['peakIntensity'] as num?)?.toDouble() ?? metrics?.peakIntensity,
      aucToPeakIntensityMinutes:
          metrics?.aucToPeakIntensityMinutes ??
          (json['aucToPeakIntensityMinutes'] as num?)?.toDouble() ??
          ((json['aucToPeak'] as num?)?.toDouble() ?? 0) / 60,
    );
  }
}

class RecordingMetrics {
  const RecordingMetrics({
    required this.peakIndex,
    required this.peakTimeMinutes,
    required this.peakIntensity,
    required this.aucToPeakIntensityMinutes,
  });

  final int peakIndex;
  final double peakTimeMinutes;
  final double peakIntensity;
  final double aucToPeakIntensityMinutes;
}

double _measurementTimeSeconds(DataPoint point) =>
    point.sourceElapsedSeconds ?? point.timestamp.millisecondsSinceEpoch / 1000;

RecordingMetrics? calculateRecordingMetrics(List<DataPoint> points) {
  if (points.isEmpty) return null;

  var peakIndex = 0;
  for (var index = 1; index < points.length; index++) {
    if (points[index].value > points[peakIndex].value) peakIndex = index;
  }

  var auc = 0.0;
  for (var index = 1; index <= peakIndex; index++) {
    final previous = points[index - 1];
    final current = points[index];
    final elapsedMinutes =
        (_measurementTimeSeconds(current) - _measurementTimeSeconds(previous)) /
        60;
    auc += (previous.value + current.value) * 0.5 * elapsedMinutes;
  }

  final peakTimeMinutes =
      (_measurementTimeSeconds(points[peakIndex]) -
          _measurementTimeSeconds(points.first)) /
      60;
  return RecordingMetrics(
    peakIndex: peakIndex,
    peakTimeMinutes: peakTimeMinutes,
    peakIntensity: points[peakIndex].value,
    aucToPeakIntensityMinutes: auc,
  );
}

String _clockTime(DateTime time) {
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${time.hour < 12 ? 'AM' : 'PM'}';
}

String _utcLabel(DateTime time) =>
    '${time.toUtc().toIso8601String().replaceFirst('T', ' ').replaceFirst('Z', '')} UTC';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _storageKey = 'recordings';

  List<Recording> _recordings = [];
  Recording? _selected;
  String? _storageError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRecordings();
  }

  Future<void> _loadRecordings() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final serialized = preferences.getString(_storageKey);
      if (serialized != null) {
        final records = (jsonDecode(serialized) as List<dynamic>)
            .map((item) => Recording.fromJson(item as Map<String, dynamic>))
            .toList();
        if (mounted) setState(() => _recordings = records);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _storageError = 'Could not load recordings: $error');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _startRecording() async {
    final recording = await Navigator.of(
      context,
    ).push<Recording>(MaterialPageRoute(builder: (_) => const RecordingPage()));
    if (recording == null || !mounted) return;

    try {
      final updated = [recording, ..._recordings];
      final didSave = await (await SharedPreferences.getInstance()).setString(
        _storageKey,
        jsonEncode(updated.map((item) => item.toJson()).toList()),
      );
      if (!didSave) throw StateError('Local storage declined the recording.');
      if (mounted) {
        setState(() {
          _recordings = updated;
          _selected = null;
          _storageError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _storageError = 'Could not save recording: $error');
      }
    }
  }

  Future<void> _shareRecording(Recording recording) async {
    final format = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Export recording',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ListTile(
                leading: const Icon(Icons.data_object),
                title: const Text('JSON'),
                subtitle: const Text('Full recording with UTC timestamps'),
                onTap: () => Navigator.pop(context, 'json'),
              ),
              ListTile(
                leading: const Icon(Icons.table_chart_outlined),
                title: const Text('CSV'),
                subtitle: const Text('Data points and event rows'),
                onTap: () => Navigator.pop(context, 'csv'),
              ),
            ],
          ),
        ),
      ),
    );
    if (format == null || !mounted) return;

    final asJson = format == 'json';
    final extension = asJson ? 'json' : 'csv';
    final contents = asJson
        ? const JsonEncoder.withIndent('  ').convert(recording.toJson())
        : _toCsv(recording);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(contents)),
              mimeType: asJson ? 'application/json' : 'text/csv',
              name: 'recording.$extension',
            ),
          ],
          fileNameOverrides: ['recording.$extension'],
          subject: 'Recording ${recording.name}',
          title: 'Share recording',
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share recording: $error')),
        );
      }
    }
  }

  String _toCsv(Recording recording) {
    final rows = <List<String>>[
      [
        'type',
        'timestamp_utc',
        'normalized_intensity',
        'peak_time_minutes',
        'peak_intensity',
        'auc_to_peak_intensity_minutes',
        'pd0_volts',
        'pd1_volts',
        'event',
        'heart_rate_bpm',
        'ir_counts',
        'red_counts',
      ],
      [
        'summary',
        recording.endedAt.toUtc().toIso8601String(),
        '',
        recording.peakTimeMinutes?.toString() ?? '',
        recording.peakIntensity?.toString() ?? '',
        recording.aucToPeakIntensityMinutes?.toString() ?? '',
        '',
        '',
        '',
        '',
        '',
        '',
      ],
      ...recording.points.map(
        (point) => [
          'measurement',
          point.timestamp.toUtc().toIso8601String(),
          '${point.value}',
          '',
          '',
          '',
          point.pd0Volts?.toString() ?? '',
          point.pd1Volts?.toString() ?? '',
          '',
          '',
          '',
          '',
        ],
      ),
      ...recording.events.map(
        (event) => [
          'event',
          event.timestamp.toUtc().toIso8601String(),
          '',
          '',
          '',
          '',
          '',
          '',
          '"${event.text.replaceAll('"', '""')}"',
          '',
          '',
          '',
        ],
      ),
      // heart_rate_bpm is empty when no finger was on the sensor
      ...recording.pulseSamples.map(
        (sample) => [
          'pulse',
          sample.timestamp.toUtc().toIso8601String(),
          '',
          '',
          '',
          '',
          '',
          '',
          '',
          sample.heartRateBpm?.toString() ?? '',
          '${sample.irCounts}',
          '${sample.redCounts}',
        ],
      ),
    ];
    return rows.map((row) => row.join(',')).join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Field Notes'),
        actions: [
          if (selected != null)
            IconButton(
              key: const Key('share-recording'),
              tooltip: 'Share selected recording',
              onPressed: () => _shareRecording(selected),
              icon: const Icon(Icons.ios_share),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_storageError != null)
                MaterialBanner(
                  content: Text(_storageError!),
                  actions: [
                    TextButton(
                      onPressed: () => setState(() => _storageError = null),
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: FilledButton.icon(
                  key: const Key('start-recording'),
                  onPressed: _startRecording,
                  icon: const Icon(Icons.fiber_manual_record),
                  label: const Text('Start data collection'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Recordings',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (selected != null)
                      TextButton.icon(
                        onPressed: () => setState(() => _selected = null),
                        icon: const Icon(Icons.close),
                        label: const Text('Clear selection'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _recordings.isEmpty
                    ? const _EmptyRecordings()
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: _recordings.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final recording = _recordings[index];
                          return Card(
                            child: ListTile(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => RecordingPreviewPage(
                                    recording: recording,
                                  ),
                                ),
                              ),
                              leading: Icon(
                                Icons.show_chart,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              title: Text(recording.name),
                              subtitle: Text(
                                '${recording.points.length} data points · '
                                '${recording.pulseSamples.isEmpty ? '' : '${recording.pulseSamples.length} pulse samples · '}'
                                '${recording.events.length} events',
                              ),
                              trailing: Checkbox(
                                value: identical(selected, recording),
                                semanticLabel: 'Select ${recording.name}',
                                onChanged: (value) => setState(
                                  () => _selected = value == true
                                      ? recording
                                      : null,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyRecordings extends StatelessWidget {
  const _EmptyRecordings();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.insert_chart_outlined,
            size: 52,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(
            'No recordings yet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text('Start a session and your saved data will appear here.'),
        ],
      ),
    ),
  );
}

class RecordingPage extends StatefulWidget {
  const RecordingPage({super.key});

  @override
  State<RecordingPage> createState() => _RecordingPageState();
}

class _RecordingPageState extends State<RecordingPage> {
  // The board sends pulse readings every 200 ms; one a second is kept.
  static const _pulseSampleInterval = Duration(seconds: 1);

  late final DateTime _startedAt = DateTime.now().toUtc();
  final FlutterReactiveBle _ble = FlutterReactiveBle();
  final List<DataPoint> _points = [];
  final List<RecordedEvent> _events = [];
  final List<PulseSample> _pulseSamples = [];
  final Map<String, DiscoveredDevice> _devices = {};
  StreamSubscription<BleStatus>? _statusSubscription;
  StreamSubscription<DiscoveredDevice>? _scanSubscription;
  StreamSubscription<ConnectionStateUpdate>? _connectionSubscription;
  StreamSubscription<List<int>>? _measurementSubscription;
  StreamSubscription<List<int>>? _pulseSubscription;
  PulseBleReading? _latestPulse;
  Timer? _scanTimer;
  BleStatus _bleStatus = BleStatus.unknown;
  String _connectionMessage = 'Checking Bluetooth availability…';
  String? _connectingDeviceId;
  String? _connectedDeviceId;
  String? _connectedDeviceName;
  int? _lastSequence;
  int _droppedPackets = 0;
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    _statusSubscription = _ble.statusStream.listen(
      _onBleStatus,
      onError: (Object error) =>
          _setConnectionMessage('Could not read Bluetooth status: $error'),
    );
  }

  void _onBleStatus(BleStatus status) {
    if (!mounted) return;
    setState(() => _bleStatus = status);

    if (status == BleStatus.ready) {
      if (_connectedDeviceId == null && !_isScanning) {
        unawaited(_scanForDevices());
      }
      return;
    }

    _scanTimer?.cancel();
    _scanTimer = null;
    final scanSubscription = _scanSubscription;
    _scanSubscription = null;
    if (scanSubscription != null) unawaited(scanSubscription.cancel());
    setState(() {
      _isScanning = false;
      _connectionMessage = switch (status) {
        BleStatus.unknown => 'Checking Bluetooth availability…',
        BleStatus.unsupported => 'This device does not support Bluetooth LE.',
        BleStatus.unauthorized =>
          'Bluetooth permission is denied. Allow Bluetooth in Settings.',
        BleStatus.poweredOff => 'Turn on Bluetooth to find the Nano ESP32.',
        BleStatus.locationServicesDisabled =>
          'Enable location services to scan for Bluetooth devices.',
        BleStatus.ready => _connectionMessage,
      };
    });
  }

  Future<void> _scanForDevices() async {
    if (_isScanning || _bleStatus != BleStatus.ready) return;
    final previousSubscription = _scanSubscription;
    _scanSubscription = null;
    if (previousSubscription != null) await previousSubscription.cancel();
    if (!mounted || _bleStatus != BleStatus.ready) return;

    setState(() {
      _devices.clear();
      _isScanning = true;
      _connectionMessage = 'Scanning for $ppgBleDeviceName…';
    });

    try {
      _scanSubscription = _ble
          .scanForDevices(
            withServices: [ppgBleServiceId],
            scanMode: ScanMode.lowLatency,
          )
          .listen(
            (device) {
              if (!mounted) return;
              setState(() => _devices[device.id] = device);
            },
            onError: (Object error) {
              if (!mounted) return;
              setState(() {
                _isScanning = false;
                _scanSubscription = null;
                _connectionMessage = 'Bluetooth scan failed: $error';
              });
            },
          );
      _scanTimer = Timer(
        const Duration(seconds: 15),
        () => unawaited(_finishScan()),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _scanSubscription = null;
        _connectionMessage = 'Bluetooth scan failed: $error';
      });
    }
  }

  Future<void> _finishScan() async {
    _scanTimer?.cancel();
    _scanTimer = null;
    final subscription = _scanSubscription;
    _scanSubscription = null;
    if (subscription != null) await subscription.cancel();
    if (!mounted || !_isScanning) return;

    setState(() {
      _isScanning = false;
      _connectionMessage = _devices.isEmpty
          ? 'No Nano ESP32 found. Check power and tap Scan to retry.'
          : 'Select the Nano ESP32 to connect.';
    });
  }

  Future<void> _connectToDevice(DiscoveredDevice device) async {
    if (_connectingDeviceId != null || _connectedDeviceId != null) return;
    await _finishScan();
    if (!mounted) return;

    final name = device.name.isEmpty ? ppgBleDeviceName : device.name;
    setState(() {
      _connectingDeviceId = device.id;
      _connectionMessage = 'Connecting to $name…';
    });

    final characteristic = QualifiedCharacteristic(
      serviceId: ppgBleServiceId,
      characteristicId: ppgBleMeasurementId,
      deviceId: device.id,
    );
    final pulseCharacteristic = QualifiedCharacteristic(
      serviceId: ppgBleServiceId,
      characteristicId: ppgBlePulseId,
      deviceId: device.id,
    );

    try {
      _connectionSubscription = _ble
          .connectToDevice(
            id: device.id,
            servicesWithCharacteristicsToDiscover: {
              ppgBleServiceId: [ppgBleMeasurementId, ppgBlePulseId],
            },
            connectionTimeout: const Duration(seconds: 12),
          )
          .listen(
            (update) {
              if (!mounted) return;
              if (update.connectionState == DeviceConnectionState.connected) {
                setState(() {
                  _connectingDeviceId = null;
                  _connectedDeviceId = device.id;
                  _connectedDeviceName = name;
                  _connectionMessage = 'Connected. Waiting for measurements…';
                });
                _measurementSubscription ??= _ble
                    .subscribeToCharacteristic(characteristic)
                    .listen(
                      _onMeasurementPacket,
                      onError: (Object error) => _setConnectionMessage(
                        'Measurement stream failed: $error',
                      ),
                    );
                _pulseSubscription ??= _ble
                    .subscribeToCharacteristic(pulseCharacteristic)
                    .listen(
                      _onPulsePacket,
                      // The replay sketch has no pulse sensor; carry on
                      // with fluorescence only.
                      onError: (Object _) {},
                    );
              } else if (update.connectionState ==
                  DeviceConnectionState.disconnected) {
                unawaited(_cancelSensorStreams());
                setState(() {
                  _connectingDeviceId = null;
                  _connectedDeviceId = null;
                  _connectedDeviceName = null;
                  _lastSequence = null;
                  _latestPulse = null;
                  _connectionMessage = 'Disconnected from $name.';
                });
                _connectionSubscription = null;
              } else if (update.connectionState ==
                  DeviceConnectionState.connecting) {
                _setConnectionMessage('Connecting to $name…');
              }
            },
            onError: (Object error) {
              if (!mounted) return;
              unawaited(_cancelSensorStreams());
              _connectionSubscription = null;
              setState(() {
                _connectingDeviceId = null;
                _connectedDeviceId = null;
                _connectedDeviceName = null;
                _latestPulse = null;
                _connectionMessage = 'Could not connect to $name: $error';
              });
            },
          );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _connectingDeviceId = null;
        _connectionMessage = 'Could not connect to $name: $error';
      });
    }
  }

  void _onMeasurementPacket(List<int> packet) {
    if (!mounted) return;
    try {
      final measurement = PpgBleMeasurement.fromPacket(packet);
      setState(() {
        final previousSequence = _lastSequence;
        if (previousSequence != null) {
          final expected = (previousSequence + 1) & 0xFFFFFFFF;
          final missing = (measurement.sequence - expected) & 0xFFFFFFFF;
          if (missing < 0x80000000) _droppedPackets += missing;
        }
        _lastSequence = measurement.sequence;
        _points.add(
          DataPoint(
            timestamp: DateTime.now().toUtc(),
            value: measurement.normalizedIntensity,
            sourceElapsedSeconds: measurement.sourceElapsedSeconds,
            pd0Volts: measurement.pd0Volts,
            pd1Volts: measurement.pd1Volts,
          ),
        );
        _connectionMessage = _droppedPackets == 0
            ? 'Receiving live measurements.'
            : 'Receiving live measurements · $_droppedPackets packets missed.';
      });
    } on FormatException catch (error) {
      _setConnectionMessage('Ignored invalid sensor packet: $error');
    }
  }

  void _onPulsePacket(List<int> packet) {
    if (!mounted) return;
    final PulseBleReading reading;
    try {
      reading = PulseBleReading.fromPacket(packet);
    } on FormatException {
      return; // skip it: the next reading follows within 200 ms
    }
    final now = DateTime.now().toUtc();
    setState(() {
      _latestPulse = reading;
      final last = _pulseSamples.isEmpty ? null : _pulseSamples.last;
      if (last == null ||
          now.difference(last.timestamp) >= _pulseSampleInterval) {
        _pulseSamples.add(
          PulseSample(
            timestamp: now,
            heartRateBpm: reading.heartRateBpm,
            irCounts: reading.irCounts,
            redCounts: reading.redCounts,
          ),
        );
      }
    });
  }

  Future<void> _cancelSensorStreams() async {
    final subscriptions = [_measurementSubscription, _pulseSubscription];
    _measurementSubscription = null;
    _pulseSubscription = null;
    for (final subscription in subscriptions) {
      if (subscription != null) await subscription.cancel();
    }
  }

  Future<void> _disconnect() async {
    final connectionSubscription = _connectionSubscription;
    _connectionSubscription = null;
    await _cancelSensorStreams();
    if (connectionSubscription != null) {
      await connectionSubscription.cancel();
    }
    if (!mounted) return;
    setState(() {
      _connectedDeviceId = null;
      _connectedDeviceName = null;
      _connectingDeviceId = null;
      _lastSequence = null;
      _latestPulse = null;
      _connectionMessage = 'Disconnected from the Nano ESP32.';
    });
  }

  void _setConnectionMessage(String message) {
    if (mounted) setState(() => _connectionMessage = message);
  }

  Future<void> _addEvent() async {
    final pressedAt = DateTime.now().toUtc();
    final event = await showDialog<RecordedEvent>(
      context: context,
      builder: (_) => _AddEventDialog(pressedAt: pressedAt),
    );
    if (event != null && mounted) setState(() => _events.add(event));
  }

  // Either sensor's data is worth saving (the board can run with only one).
  bool get _hasData => _points.isNotEmpty || _pulseSamples.isNotEmpty;

  void _stopRecording() {
    if (!_hasData) {
      Navigator.of(context).pop();
      return;
    }
    final metrics = calculateRecordingMetrics(_points);
    Navigator.of(context).pop(
      Recording(
        startedAt: _startedAt,
        endedAt: DateTime.now().toUtc(),
        points: List.unmodifiable(_points),
        events: List.unmodifiable(_events),
        pulseSamples: List.unmodifiable(_pulseSamples),
        eventTimeScale:
            _points.isNotEmpty && _points.first.sourceElapsedSeconds != null
            ? 20
            : 1,
        peakTimeMinutes: metrics?.peakTimeMinutes,
        peakIntensity: metrics?.peakIntensity,
        aucToPeakIntensityMinutes: metrics?.aucToPeakIntensityMinutes,
      ),
    );
  }

  @override
  void dispose() {
    _scanTimer?.cancel();
    final subscriptions = [
      _statusSubscription,
      _scanSubscription,
      _connectionSubscription,
      _measurementSubscription,
      _pulseSubscription,
    ];
    for (final subscription in subscriptions) {
      if (subscription != null) unawaited(subscription.cancel());
    }
    super.dispose();
  }

  Widget _buildBluetoothPanel(BuildContext context) {
    final connected = _connectedDeviceId != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                connected ? Icons.bluetooth_connected : Icons.bluetooth,
                color: connected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
              title: Text(_connectedDeviceName ?? ppgBleDeviceName),
              subtitle: Text(_connectionMessage),
              trailing: connected
                  ? IconButton(
                      key: const Key('disconnect-ble'),
                      tooltip: 'Disconnect',
                      onPressed: _disconnect,
                      icon: const Icon(Icons.link_off),
                    )
                  : null,
            ),
            if (!connected) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('scan-ble'),
                  onPressed:
                      _isScanning ||
                          _connectingDeviceId != null ||
                          _bleStatus != BleStatus.ready
                      ? null
                      : _scanForDevices,
                  icon: _isScanning
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bluetooth_searching),
                  label: Text(_isScanning ? 'Scanning…' : 'Scan for NanoESP32'),
                ),
              ),
              for (final device in _devices.values)
                ListTile(
                  key: Key('ble-device-${device.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    device.name.isEmpty ? ppgBleDeviceName : device.name,
                  ),
                  subtitle: Text('Signal strength: ${device.rssi} dBm'),
                  trailing: _connectingDeviceId == device.id
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _connectingDeviceId == null
                      ? () => _connectToDevice(device)
                      : null,
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Data collection'),
      leading: IconButton(
        tooltip: _hasData ? 'Stop data collection' : 'Cancel session',
        onPressed: _stopRecording,
        icon: Icon(_hasData ? Icons.stop_circle_outlined : Icons.close),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Text(
                  _connectedDeviceId == null ? 'CONNECT' : 'LIVE',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text(
              'Started ${_clockTime(_startedAt.toLocal())}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Live sensor data is received over Bluetooth LE.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            _buildBluetoothPanel(context),
            const SizedBox(height: 16),
            if (_points.isNotEmpty)
              _DataChart(
                points: List.unmodifiable(_points),
                events: List.unmodifiable(_events),
                eventTimeScale: _points.first.sourceElapsedSeconds == null
                    ? 1
                    : 20,
                peakIndex: calculateRecordingMetrics(_points)!.peakIndex,
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Center(
                    child: Text(
                      _connectedDeviceId == null
                          ? 'Connect to the Nano ESP32 to receive data.'
                          : 'Waiting for the first fluorescence measurement…',
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    if (_points.isEmpty)
                      Text(
                        '—',
                        key: const Key('current-intensity'),
                        style: Theme.of(context).textTheme.displayMedium,
                      )
                    else
                      Text(
                        _points.last.value.toStringAsFixed(5),
                        key: const Key('current-intensity'),
                        style: Theme.of(context).textTheme.displayMedium,
                      ),
                    Text(
                      'Intensity',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_points.length} measurements received',
                      key: const Key('sample-progress'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    _MetricsSummary(
                      metrics: calculateRecordingMetrics(_points),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('add-event'),
                      onPressed: _addEvent,
                      icon: const Icon(Icons.event_note),
                      label: const Text('Event'),
                    ),
                  ],
                ),
              ),
            ),
            if (_latestPulse != null || _pulseSamples.isNotEmpty) ...[
              const SizedBox(height: 12),
              _PulseLiveCard(
                latest: _latestPulse,
                samples: List.unmodifiable(_pulseSamples),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('stop-recording'),
              onPressed: _hasData ? _stopRecording : null,
              icon: const Icon(Icons.stop),
              label: const Text('Stop and save recording'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MetricsSummary extends StatelessWidget {
  const _MetricsSummary({required this.metrics});

  final RecordingMetrics? metrics;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 24,
    runSpacing: 12,
    children: [
      _MetricValue(
        color: Colors.red,
        label: 'Peak time',
        value: metrics == null
            ? '—'
            : '${metrics!.peakTimeMinutes.toStringAsFixed(2)} min'
                  '\n${metrics!.peakIntensity.toStringAsPrecision(4)} intensity',
      ),
      _MetricValue(
        color: Colors.amber.shade800,
        label: 'AUC to peak',
        value: metrics == null
            ? '—'
            : '${metrics!.aucToPeakIntensityMinutes.toStringAsPrecision(4)}'
                  ' intensity·min',
      ),
    ],
  );
}

class _MetricValue extends StatelessWidget {
  const _MetricValue({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 140,
    child: Column(
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Text(
          value,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

/// Live pulse-sensor readout on the data collection screen.
class _PulseLiveCard extends StatelessWidget {
  const _PulseLiveCard({required this.latest, required this.samples});

  final PulseBleReading? latest;
  final List<PulseSample> samples;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final reading = latest;
    final bpm = reading?.heartRateBpm;
    final heartRateText = reading == null
        ? '—'
        : bpm == null
        ? 'No finger'
        : bpm <= 0
        ? 'Counting…'
        : bpm.toStringAsFixed(0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              heartRateText,
              key: const Key('current-heart-rate'),
              style: textTheme.displayMedium,
            ),
            Text('Heart rate (bpm)', style: textTheme.titleMedium),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 24,
              runSpacing: 12,
              children: [
                _MetricValue(
                  color: Colors.deepPurple,
                  label: 'Infrared (IR)',
                  value: reading == null ? '—' : '${reading.irCounts}',
                ),
                _MetricValue(
                  color: Colors.red.shade700,
                  label: 'Red',
                  value: reading == null ? '—' : '${reading.redCounts}',
                ),
              ],
            ),
            if (_HeartRateChart.canDraw(samples)) ...[
              const SizedBox(height: 16),
              _HeartRateChart(samples: samples),
            ],
            const SizedBox(height: 8),
            Text(
              '${samples.length} pulse samples saved (one per second)',
              key: const Key('pulse-progress'),
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Heart-rate summary and trend for a saved recording.
class _HeartRateSummaryCard extends StatelessWidget {
  const _HeartRateSummaryCard({required this.samples});

  final List<PulseSample> samples;

  @override
  Widget build(BuildContext context) {
    final summary = summarizeHeartRate(samples);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Heart rate', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (summary == null)
              const Text(
                'No heart rate was detected: no finger was on the pulse sensor.',
              )
            else
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 24,
                  runSpacing: 12,
                  children: [
                    _MetricValue(
                      color: Colors.red.shade700,
                      label: 'Average',
                      value: '${summary.averageBpm.toStringAsFixed(0)} bpm',
                    ),
                    _MetricValue(
                      color: Colors.red.shade700,
                      label: 'Range',
                      value:
                          '${summary.minBpm.toStringAsFixed(0)}–'
                          '${summary.maxBpm.toStringAsFixed(0)} bpm',
                    ),
                  ],
                ),
              ),
            if (_HeartRateChart.canDraw(samples)) ...[
              const SizedBox(height: 16),
              _HeartRateChart(samples: samples),
            ],
          ],
        ),
      ),
    );
  }
}

String _durationLabel(Duration duration) {
  final seconds = duration.inMilliseconds / 1000;
  if (seconds >= 60) return '${(seconds / 60).toStringAsFixed(0)} min';
  return '${seconds.toStringAsFixed(0)} sec';
}

/// Heart rate over time. The line breaks wherever no heart rate was measured.
class _HeartRateChart extends StatelessWidget {
  const _HeartRateChart({required this.samples});

  final List<PulseSample> samples;

  static bool canDraw(List<PulseSample> samples) =>
      samples.where((sample) => sample.validHeartRateBpm != null).length >= 2;

  @override
  Widget build(BuildContext context) {
    final rates = samples
        .map((sample) => sample.validHeartRateBpm)
        .whereType<double>();
    final low = (rates.reduce((a, b) => a < b ? a : b) - 5).floorToDouble();
    final high = (rates.reduce((a, b) => a > b ? a : b) + 5).ceilToDouble();
    final labelStyle = Theme.of(context).textTheme.labelSmall;
    return Column(
      children: [
        SizedBox(
          height: 140,
          width: double.infinity,
          child: CustomPaint(
            painter: _HeartRatePainter(
              samples: samples,
              low: low,
              high: high,
              lineColor: Colors.red.shade400,
              gridColor: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              '${low.toStringAsFixed(0)}–${high.toStringAsFixed(0)} bpm',
              style: labelStyle,
            ),
            const Spacer(),
            Text(
              _durationLabel(
                samples.last.timestamp.difference(samples.first.timestamp),
              ),
              style: labelStyle,
            ),
          ],
        ),
      ],
    );
  }
}

class _HeartRatePainter extends CustomPainter {
  const _HeartRatePainter({
    required this.samples,
    required this.low,
    required this.high,
    required this.lineColor,
    required this.gridColor,
  });

  final List<PulseSample> samples;
  final double low;
  final double high;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var index = 0; index < 3; index++) {
      final y = size.height * index / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final start = samples.first.timestamp;
    final spanMs = samples.last.timestamp.difference(start).inMilliseconds;
    final totalMs = spanMs <= 0 ? 1.0 : spanMs.toDouble();
    final range = (high - low).clamp(1.0, double.infinity);
    final path = Path();
    var penDown = false;
    for (final sample in samples) {
      final bpm = sample.validHeartRateBpm;
      if (bpm == null) {
        penDown = false;
        continue;
      }
      final x =
          size.width *
          sample.timestamp.difference(start).inMilliseconds /
          totalMs;
      final y = size.height - size.height * (bpm - low) / range;
      if (penDown) {
        path.lineTo(x, y);
      } else {
        path.moveTo(x, y);
      }
      penDown = true;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _HeartRatePainter oldDelegate) =>
      oldDelegate.samples != samples ||
      oldDelegate.low != low ||
      oldDelegate.high != high ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor;
}

class _AddEventDialog extends StatefulWidget {
  const _AddEventDialog({required this.pressedAt});

  final DateTime pressedAt;

  @override
  State<_AddEventDialog> createState() => _AddEventDialogState();
}

class _AddEventDialogState extends State<_AddEventDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Log an event'),
    content: TextField(
      key: const Key('event-text'),
      controller: _controller,
      autofocus: true,
      maxLines: 4,
      minLines: 2,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: 'Describe what happened…',
        border: OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(
        key: const Key('cancel-event'),
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('confirm-event'),
        onPressed: () {
          final text = _controller.text.trim();
          if (text.isNotEmpty) {
            Navigator.pop(
              context,
              RecordedEvent(timestamp: widget.pressedAt, text: text),
            );
          }
        },
        child: const Text('Add'),
      ),
    ],
  );
}

class RecordingPreviewPage extends StatelessWidget {
  const RecordingPreviewPage({required this.recording, super.key});

  final Recording recording;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(recording.name)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // A pulse-only recording has no fluorescence points to chart.
            if (recording.points.isNotEmpty) ...[
              _DataChart(
                points: recording.points,
                events: recording.events,
                eventTimeScale: recording.eventTimeScale,
                peakIndex:
                    calculateRecordingMetrics(recording.points)?.peakIndex ?? 0,
              ),
              const SizedBox(height: 16),
              _MetricsSummary(
                metrics:
                    recording.peakTimeMinutes == null ||
                        recording.peakIntensity == null ||
                        recording.aucToPeakIntensityMinutes == null
                    ? null
                    : RecordingMetrics(
                        peakIndex: 0,
                        peakTimeMinutes: recording.peakTimeMinutes!,
                        peakIntensity: recording.peakIntensity!,
                        aucToPeakIntensityMinutes:
                            recording.aucToPeakIntensityMinutes!,
                      ),
              ),
              const SizedBox(height: 16),
            ],
            if (recording.pulseSamples.isNotEmpty) ...[
              _HeartRateSummaryCard(samples: recording.pulseSamples),
              const SizedBox(height: 16),
            ],
            Text('Key events', style: Theme.of(context).textTheme.titleLarge),
            if (recording.events.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('No events were logged in this recording.'),
              )
            else
              ...recording.events.map(
                (event) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bookmark_added_outlined),
                  title: Text(event.text),
                  subtitle: Text(_utcLabel(event.timestamp)),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'Started ${_utcLabel(recording.startedAt)} · '
              'Stopped ${_utcLabel(recording.endedAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ),
  );
}

class _DataChart extends StatelessWidget {
  const _DataChart({
    required this.points,
    required this.events,
    required this.eventTimeScale,
    required this.peakIndex,
  });

  final List<DataPoint> points;
  final List<RecordedEvent> events;
  final double eventTimeScale;
  final int peakIndex;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final minValue = points
        .map((point) => point.value)
        .reduce((a, b) => a < b ? a : b)
        .toDouble();
    final maxValue = points
        .map((point) => point.value)
        .reduce((a, b) => a > b ? a : b)
        .toDouble();
    final range = maxValue - minValue;
    final padding = range == 0
        ? (maxValue.abs() * 0.1).clamp(0.000001, double.infinity)
        : range * 0.15;
    final lowCandidate = minValue - padding;
    final highCandidate = maxValue + padding;
    final low = lowCandidate < 0 ? lowCandidate : 0.0;
    final high = highCandidate > 0 ? highCandidate : 0.000001;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Fluorescence intensity',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 268,
              width: double.infinity,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const inset = 18.0;
                  const chartTop = 18.0;
                  const chartBottomInset = 28.0;
                  final chartWidth = constraints.maxWidth - inset * 2;
                  final chartHeight = 268 - chartTop - chartBottomInset;
                  final usesSourceTime =
                      points.first.sourceElapsedSeconds != null;
                  final firstTime = _chartTimeFor(points.first);
                  final timeRange = (_chartTimeFor(points.last) - firstTime)
                      .clamp(usesSourceTime ? 1.0 : 1000.0, double.infinity);
                  final valueRange = (high - low).clamp(
                    0.000001,
                    double.infinity,
                  );
                  return Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _DataChartPainter(
                            points: points,
                            low: low,
                            high: high,
                            lineColor: colorScheme.primary,
                            gridColor: colorScheme.outlineVariant,
                            peakIndex: peakIndex,
                            events: events,
                            eventTimeScale: eventTimeScale,
                          ),
                        ),
                      ),
                      Positioned(
                        left: inset,
                        bottom: 0,
                        child: Text(
                          _elapsedLabel(points.first, points.first),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                      Positioned(
                        right: inset,
                        bottom: 0,
                        child: Text(
                          _elapsedLabel(points.last, points.first),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                      for (final event in events)
                        Builder(
                          builder: (context) {
                            final chartEventTime = _eventChartTime(
                              event,
                              points.first,
                              eventTimeScale,
                            );
                            final progress =
                                ((chartEventTime - firstTime) / timeRange)
                                    .clamp(0.0, 1.0);
                            final value = _valueAt(points, chartEventTime);
                            final x = inset + chartWidth * progress;
                            final y =
                                chartTop +
                                chartHeight -
                                (value - low) / valueRange * chartHeight;
                            return Positioned(
                              left: (x - 46)
                                  .clamp(0.0, constraints.maxWidth - 92)
                                  .toDouble(),
                              top: (y - 30).clamp(0.0, 220.0).toDouble(),
                              child: Tooltip(
                                message:
                                    '${event.text} · ${_utcLabel(event.timestamp)}',
                                child: Material(
                                  color: colorScheme.tertiaryContainer,
                                  elevation: 2,
                                  shape: const StadiumBorder(),
                                  child: InkWell(
                                    customBorder: const StadiumBorder(),
                                    onTap: () => showDialog<void>(
                                      context: context,
                                      builder: (context) => AlertDialog(
                                        title: const Text('Recorded event'),
                                        content: Text(
                                          '${event.text}\n\n${_utcLabel(event.timestamp)}',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context),
                                            child: const Text('Close'),
                                          ),
                                        ],
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      child: Text(
                                        event.text,
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _elapsedLabel(DataPoint point, DataPoint firstPoint) {
    final seconds =
        point.sourceElapsedSeconds != null &&
            firstPoint.sourceElapsedSeconds != null
        ? point.sourceElapsedSeconds! - firstPoint.sourceElapsedSeconds!
        : point.timestamp.difference(firstPoint.timestamp).inMilliseconds /
              1000;
    if (point.sourceElapsedSeconds != null &&
        firstPoint.sourceElapsedSeconds != null) {
      return '${(seconds / 60).toStringAsFixed(0)} min';
    }
    if (seconds >= 60) return '${(seconds / 60).toStringAsFixed(0)} min';
    return '${seconds.toStringAsFixed(0)} sec';
  }

  double _valueAt(List<DataPoint> points, double chartTime) {
    for (var index = 1; index < points.length; index++) {
      final previous = points[index - 1];
      final next = points[index];
      final previousTime = _chartTimeFor(previous);
      final nextTime = _chartTimeFor(next);
      if (chartTime <= nextTime) {
        final duration = nextTime - previousTime;
        if (duration <= 0) return next.value;
        final progress = (chartTime - previousTime) / duration;
        return previous.value + (next.value - previous.value) * progress;
      }
    }
    return points.last.value.toDouble();
  }
}

class _DataChartPainter extends CustomPainter {
  const _DataChartPainter({
    required this.points,
    required this.low,
    required this.high,
    required this.lineColor,
    required this.gridColor,
    required this.peakIndex,
    required this.events,
    required this.eventTimeScale,
  });

  final List<DataPoint> points;
  final double low;
  final double high;
  final Color lineColor;
  final Color gridColor;
  final int peakIndex;
  final List<RecordedEvent> events;
  final double eventTimeScale;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 18.0;
    const top = 18.0;
    const bottomInset = 28.0;
    final chart = Rect.fromLTWH(
      inset,
      top,
      size.width - inset * 2,
      size.height - top - bottomInset,
    );
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var index = 0; index < 4; index++) {
      final y = chart.top + chart.height * index / 3;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }
    final firstTime = _chartTimeFor(points.first);
    final timeRange = (_chartTimeFor(points.last) - firstTime).clamp(
      points.first.sourceElapsedSeconds == null ? 1000.0 : 1.0,
      double.infinity,
    );
    final coordinates = points.map((point) {
      final timeProgress = (_chartTimeFor(point) - firstTime) / timeRange;
      final valueProgress = (point.value - low) / (high - low);
      return Offset(
        chart.left + chart.width * timeProgress,
        chart.bottom - chart.height * valueProgress,
      );
    }).toList();
    final areaPeakIndex = peakIndex.clamp(0, coordinates.length - 1);
    if (areaPeakIndex > 0) {
      final baselineY =
          chart.bottom -
          chart.height * ((0 - low) / (high - low)).clamp(0.0, 1.0);
      final area = Path()
        ..moveTo(coordinates.first.dx, baselineY)
        ..lineTo(coordinates.first.dx, coordinates.first.dy);
      for (final point in coordinates.skip(1).take(areaPeakIndex)) {
        area.lineTo(point.dx, point.dy);
      }
      area
        ..lineTo(coordinates[areaPeakIndex].dx, baselineY)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..color = Colors.amber.withValues(alpha: 0.28)
          ..style = PaintingStyle.fill,
      );
    }

    final peak = coordinates[areaPeakIndex];
    final peakPaint = Paint()
      ..color = Colors.red
      ..strokeWidth = 1.5;
    canvas
      ..drawLine(
        Offset(peak.dx, chart.top),
        Offset(peak.dx, chart.bottom),
        peakPaint,
      )
      ..drawLine(
        Offset(chart.left, peak.dy),
        Offset(chart.right, peak.dy),
        peakPaint,
      );

    final eventPaint = Paint()
      ..color = Colors.deepPurple.withValues(alpha: 0.7)
      ..strokeWidth = 1.5;
    for (final event in events) {
      final eventTime = _eventChartTime(event, points.first, eventTimeScale);
      final progress = ((eventTime - firstTime) / timeRange).clamp(0.0, 1.0);
      final x = chart.left + chart.width * progress;
      canvas.drawLine(
        Offset(x, chart.top),
        Offset(x, chart.bottom),
        eventPaint,
      );
    }
    if (coordinates.length > 1) {
      final path = Path()..moveTo(coordinates.first.dx, coordinates.first.dy);
      for (final point in coordinates.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = lineColor
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (final point in coordinates) {
      canvas
        ..drawCircle(
          point,
          6,
          Paint()..color = lineColor.withValues(alpha: 0.18),
        )
        ..drawCircle(point, 3.5, Paint()..color = lineColor);
    }
  }

  @override
  bool shouldRepaint(covariant _DataChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.low != low ||
      oldDelegate.high != high ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.peakIndex != peakIndex ||
      oldDelegate.events != events ||
      oldDelegate.eventTimeScale != eventTimeScale;
}

double _eventChartTime(
  RecordedEvent event,
  DataPoint firstPoint,
  double eventTimeScale,
) => firstPoint.sourceElapsedSeconds == null
    ? event.timestamp.millisecondsSinceEpoch.toDouble()
    : firstPoint.sourceElapsedSeconds! +
          event.timestamp.difference(firstPoint.timestamp).inMicroseconds /
              Duration.microsecondsPerSecond *
              eventTimeScale;
