import 'env_stub.dart' if (dart.library.io) 'env_io.dart' as platform;

/// True inside `flutter test`. Tests always run on the on-device store with
/// the sample data, so they never touch Firebase.
final bool isRunningTests = platform.isFlutterTest;

/// Firestore and Google sign-in. On for every normal build; tests, and a
/// build made with `--dart-define=USE_FIREBASE=false`, use on-device data.
final bool kUseFirebase =
    const bool.fromEnvironment('USE_FIREBASE', defaultValue: true) &&
    !isRunningTests;

/// Sample data with one-tap demo accounts. Only for tests and for an offline
/// preview built with `--dart-define=USE_FIREBASE=false
/// --dart-define=DEMO_MODE=true`. Never part of a real build.
final bool kDemoMode =
    isRunningTests ||
    (!kUseFirebase && const bool.fromEnvironment('DEMO_MODE'));

/// Point the app at the local Firebase emulators (development only).
const kUseEmulators = bool.fromEnvironment('USE_EMULATORS');
const kEmulatorHost = String.fromEnvironment(
  'EMULATOR_HOST',
  defaultValue: 'localhost',
);
