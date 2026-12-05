import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Configurable Firebase options.
///
/// Running `flutterfire configure` in this folder will overwrite this file
/// with your project's real settings (see BACKEND.md).
/// Alternatively, you can pass credentials at build time using `--dart-define`.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not configured for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAgWzb7_k4xyVpuwf6k9J10T-6nqdY5ea8',
    appId: '1:511895429566:web:ebf2075d43b7a9890099ef',
    messagingSenderId: '511895429566',
    projectId: 'gfgos-768a7',
    authDomain: 'gfgos-768a7.firebaseapp.com',
    storageBucket: 'gfgos-768a7.firebasestorage.app',
    measurementId: 'G-ZE568WP96D',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAmDmvDIsu2GZMkAmamo5jzlcavW7F60gk',
    appId: '1:511895429566:android:f5db9ca8a969c5670099ef',
    messagingSenderId: '511895429566',
    projectId: 'gfgos-768a7',
    storageBucket: 'gfgos-768a7.firebasestorage.app',
  );
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyB7xikqnrm4NVhMYApHTgxmR-ZKoj1wGyM',
    appId: '1:511895429566:ios:4391f9ef1427c1220099ef',
    messagingSenderId: '511895429566',
    projectId: 'gfgos-768a7',
    storageBucket: 'gfgos-768a7.firebasestorage.app',
    iosClientId: '511895429566-57frt09vqraq5nqnmdjeq8tca39qvpht.apps.googleusercontent.com',
    iosBundleId: 'com.example.gfghub',
  );
  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyB7xikqnrm4NVhMYApHTgxmR-ZKoj1wGyM',
    appId: '1:511895429566:ios:4391f9ef1427c1220099ef',
    messagingSenderId: '511895429566',
    projectId: 'gfgos-768a7',
    storageBucket: 'gfgos-768a7.firebasestorage.app',
    iosClientId: '511895429566-57frt09vqraq5nqnmdjeq8tca39qvpht.apps.googleusercontent.com',
    iosBundleId: 'com.example.gfghub',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyAgWzb7_k4xyVpuwf6k9J10T-6nqdY5ea8',
    appId: '1:511895429566:web:adf19623772c1a7a0099ef',
    messagingSenderId: '511895429566',
    projectId: 'gfgos-768a7',
    authDomain: 'gfgos-768a7.firebaseapp.com',
    storageBucket: 'gfgos-768a7.firebasestorage.app',
    measurementId: 'G-KTNJGHBFS9',
  );
}
