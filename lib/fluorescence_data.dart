const fluorescenceTimeSeriesAsset =
    'PPG_Fluorescence_Data/Data Collection/Participant 1/'
    'Data array - Fluorescence vs time.txt';

class FluorescenceSample {
  const FluorescenceSample({
    required this.elapsedSeconds,
    required this.intensity,
  });

  final double elapsedSeconds;
  final double intensity;
}

List<FluorescenceSample> parseFluorescenceTimeSeries(String contents) {
  final samples = <FluorescenceSample>[];
  var lineNumber = 0;

  for (final line in contents.split(RegExp(r'\r?\n'))) {
    lineNumber++;
    final trimmed = line.replaceFirst('\uFEFF', '').trim();
    if (trimmed.isEmpty) continue;

    final columns = trimmed.split(RegExp(r'[\s,]+'));
    if (columns.length != 2) {
      throw FormatException('Expected two columns at line $lineNumber.', line);
    }

    final elapsedSeconds = double.tryParse(columns[0]);
    final intensity = double.tryParse(columns[1]);
    if (elapsedSeconds == null ||
        intensity == null ||
        !elapsedSeconds.isFinite ||
        !intensity.isFinite ||
        elapsedSeconds < 0 ||
        intensity < 0) {
      throw FormatException(
        'Invalid elapsed time or intensity at line $lineNumber.',
        line,
      );
    }
    if (samples.isNotEmpty && elapsedSeconds <= samples.last.elapsedSeconds) {
      throw FormatException(
        'Elapsed times must be strictly increasing at line $lineNumber.',
        line,
      );
    }

    samples.add(
      FluorescenceSample(elapsedSeconds: elapsedSeconds, intensity: intensity),
    );
  }

  if (samples.length < 2) {
    throw const FormatException(
      'The fluorescence time series must contain at least two samples.',
    );
  }
  return List.unmodifiable(samples);
}
