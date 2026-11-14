# Field Notes

A Flutter app for recording manually entered values and time-stamped events.

## Use

- Start a collection session from the home screen.
- Use **+** and **−** to record value changes; each change is added to the live chart with its UTC timestamp.
- Use **Event** to add a note. Events are timestamped in UTC, shown as selectable markers on the chart, and listed in the saved recording.
- Stop the session to save it locally. Select a saved recording to share it as JSON or CSV with another app.

Recordings remain on the device using local preferences. This version records values entered with the **+** and **−** buttons; it does not collect data from device sensors.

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
