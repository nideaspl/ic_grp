# Field Notes

A Flutter app for replaying PPG fluorescence time-series data and logging
time-stamped events.

## Use

- Start a collection session from the home screen. The bundled
  `Data array - Fluorescence vs time.txt` file is read as elapsed seconds and
  fluorescence intensity columns.
- Source samples are about one minute apart. For demonstration, the app adds
  one sample to the live chart every second and labels the chart in source time.
- Use **Event** to add a note. Events are timestamped in UTC, shown as selectable markers on the chart, and listed in the saved recording.
- Stop the session to save it locally. Select a saved recording to share it as JSON or CSV with another app.

Recordings remain on the device using local preferences. The bundled data is a
demonstration replay; the app does not stream live readings from a sensor.

## Development

```sh
flutter pub get
flutter run
flutter test
flutter analyze
```

The iOS project targets iOS 15.0 and supports iPhone and iPad. A local iOS debug build can be checked with:

```sh
flutter build ios --debug --no-codesign
```
