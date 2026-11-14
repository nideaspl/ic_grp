import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fluorescence_data.dart';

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
  });

  final DateTime timestamp;
  final double value;
  final double? sourceElapsedSeconds;

  Map<String, Object?> toJson() => {
    'timestamp': timestamp.toUtc().toIso8601String(),
    'value': value,
    'sourceElapsedSeconds': sourceElapsedSeconds,
  };

  factory DataPoint.fromJson(Map<String, dynamic> json) => DataPoint(
    timestamp: DateTime.parse(json['timestamp'] as String).toUtc(),
    value: (json['value'] as num).toDouble(),
    sourceElapsedSeconds: (json['sourceElapsedSeconds'] as num?)?.toDouble(),
  );
}

double _chartTimeFor(DataPoint point) =>
    point.sourceElapsedSeconds ??
    point.timestamp.millisecondsSinceEpoch.toDouble();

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
    this.eventTimeScale = 1,
  });

  final DateTime startedAt;
  final DateTime endedAt;
  final List<DataPoint> points;
  final List<RecordedEvent> events;
  final double eventTimeScale;

  String get name {
    final local = startedAt.toLocal();
    final date =
        '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
    return '$date · ${_clockTime(local)}';
  }

  Map<String, Object> toJson() => {
    'startedAt': startedAt.toUtc().toIso8601String(),
    'endedAt': endedAt.toUtc().toIso8601String(),
    'points': points.map((point) => point.toJson()).toList(),
    'events': events.map((event) => event.toJson()).toList(),
    'eventTimeScale': eventTimeScale,
  };

  factory Recording.fromJson(Map<String, dynamic> json) => Recording(
    startedAt: DateTime.parse(json['startedAt'] as String).toUtc(),
    endedAt: DateTime.parse(json['endedAt'] as String).toUtc(),
    points: (json['points'] as List<dynamic>)
        .map((item) => DataPoint.fromJson(item as Map<String, dynamic>))
        .toList(),
    events: (json['events'] as List<dynamic>)
        .map((item) => RecordedEvent.fromJson(item as Map<String, dynamic>))
        .toList(),
    eventTimeScale: (json['eventTimeScale'] as num?)?.toDouble() ?? 1,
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
      ['type', 'timestamp_utc', 'value', 'event'],
      ...recording.points.map(
        (point) => [
          'data',
          point.timestamp.toUtc().toIso8601String(),
          '${point.value}',
          '',
        ],
      ),
      ...recording.events.map(
        (event) => [
          'event',
          event.timestamp.toUtc().toIso8601String(),
          '',
          '"${event.text.replaceAll('"', '""')}"',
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
  static const _demoPlaybackRate = 60.0;

  late final DateTime _startedAt = DateTime.now().toUtc();
  final List<DataPoint> _points = [];
  final List<RecordedEvent> _events = [];
  List<FluorescenceSample> _samples = [];
  Timer? _timer;
  int _nextSampleIndex = 0;
  bool _isLoading = true;
  String? _loadError;

  bool get _isReady => !_isLoading && _loadError == null && _samples.isNotEmpty;
  bool get _isComplete => _isReady && _nextSampleIndex == _samples.length;

  @override
  void initState() {
    super.initState();
    _loadDataset();
  }

  Future<void> _loadDataset() async {
    _timer?.cancel();
    if (mounted && !_isLoading) {
      setState(() {
        _isLoading = true;
        _loadError = null;
        _points.clear();
        _samples = [];
      });
    }

    try {
      final contents = await rootBundle.loadString(fluorescenceTimeSeriesAsset);
      final samples = parseFluorescenceTimeSeries(contents);
      if (!mounted) return;
      setState(() {
        _samples = samples;
        _nextSampleIndex = 1;
        _points
          ..clear()
          ..add(
            DataPoint(
              timestamp: _startedAt,
              value: samples.first.intensity,
              sourceElapsedSeconds: 0,
            ),
          );
        _isLoading = false;
        _loadError = null;
      });
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _appendNextSample(),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Could not load fluorescence data: $error';
      });
    }
  }

  void _appendNextSample() {
    if (_nextSampleIndex >= _samples.length) {
      _timer?.cancel();
      return;
    }

    final sample = _samples[_nextSampleIndex];
    setState(() {
      _points.add(
        DataPoint(
          timestamp: DateTime.now().toUtc(),
          value: sample.intensity,
          sourceElapsedSeconds:
              sample.elapsedSeconds - _samples.first.elapsedSeconds,
        ),
      );
      _nextSampleIndex++;
    });
    if (_nextSampleIndex == _samples.length) _timer?.cancel();
  }

  Future<void> _addEvent() async {
    final event = await showDialog<RecordedEvent>(
      context: context,
      builder: (_) => const _AddEventDialog(),
    );
    if (event != null && mounted) setState(() => _events.add(event));
  }

  void _stopRecording() {
    _timer?.cancel();
    Navigator.of(context).pop(
      Recording(
        startedAt: _startedAt,
        endedAt: DateTime.now().toUtc(),
        points: List.unmodifiable(_points),
        events: List.unmodifiable(_events),
        eventTimeScale: _demoPlaybackRate,
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Data collection'),
      leading: IconButton(
        tooltip: _isReady ? 'Stop data collection' : 'Cancel data loading',
        onPressed: _isReady
            ? _stopRecording
            : () => Navigator.of(context).pop(),
        icon: Icon(_isReady ? Icons.stop_circle_outlined : Icons.close),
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
                  _isComplete ? 'DATA COMPLETE' : 'LIVE',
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
        child: _isLoading
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Loading fluorescence time series…'),
                  ],
                ),
              )
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _loadError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _loadDataset,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  Text(
                    'Started ${_clockTime(_startedAt.toLocal())}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Fluorescence samples play at 1 second per source minute.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  _DataChart(
                    points: _points,
                    events: _events,
                    recordingStartedAt: _startedAt,
                    eventTimeScale: _demoPlaybackRate,
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            _points.last.value.toStringAsFixed(5),
                            key: const Key('current-intensity'),
                            style: Theme.of(context).textTheme.displayMedium,
                          ),
                          Text(
                            'Fluorescence intensity',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sample ${_points.length} of ${_samples.length}',
                            key: const Key('sample-progress'),
                            style: Theme.of(context).textTheme.bodySmall,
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
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('stop-recording'),
                    onPressed: _stopRecording,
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

class _AddEventDialog extends StatefulWidget {
  const _AddEventDialog();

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
              RecordedEvent(timestamp: DateTime.now().toUtc(), text: text),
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
            _DataChart(
              points: recording.points,
              events: recording.events,
              recordingStartedAt: recording.startedAt,
              eventTimeScale: recording.eventTimeScale,
            ),
            const SizedBox(height: 16),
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
    required this.recordingStartedAt,
    required this.eventTimeScale,
  });

  final List<DataPoint> points;
  final List<RecordedEvent> events;
  final DateTime recordingStartedAt;
  final double eventTimeScale;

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
    final range = maxValue == minValue ? 2.0 : (maxValue - minValue) * 1.3;
    final low = maxValue == minValue ? minValue - 1 : minValue - range * 0.15;
    final high = maxValue == minValue ? maxValue + 1 : maxValue + range * 0.15;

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
                  final valueRange = (high - low).clamp(1.0, double.infinity);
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
                            final chartEventTime = usesSourceTime
                                ? event.timestamp
                                          .difference(recordingStartedAt)
                                          .inMicroseconds /
                                      Duration.microsecondsPerSecond *
                                      eventTimeScale
                                : event.timestamp.millisecondsSinceEpoch
                                      .toDouble();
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
  });

  final List<DataPoint> points;
  final double low;
  final double high;
  final Color lineColor;
  final Color gridColor;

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
      oldDelegate.gridColor != gridColor;
}
