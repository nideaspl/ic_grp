import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/fluorescence_data.dart';

void main() {
  test('parses tab- or space-separated elapsed-time and intensity columns', () {
    final samples = parseFluorescenceTimeSeries(
      '\uFEFF12.5\t0.00012\r\n72.5 0.00011\n',
    );

    expect(samples, hasLength(2));
    expect(samples.first.elapsedSeconds, 12.5);
    expect(samples.first.intensity, 0.00012);
    expect(samples.last.elapsedSeconds, 72.5);
    expect(samples.last.intensity, 0.00011);
  });

  test('rejects malformed or non-increasing time-series rows', () {
    expect(
      () => parseFluorescenceTimeSeries('0\t0.1\nnot-a-time\t0.2'),
      throwsFormatException,
    );
    expect(
      () => parseFluorescenceTimeSeries('10\t0.1\n9\t0.2'),
      throwsFormatException,
    );
  });
}
