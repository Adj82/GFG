import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app/app.dart';
import 'core/utils/errors.dart';
import 'data/local/local_store.dart';
import 'data/providers.dart';
import 'data/seed/seed.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Last line of defence: an action that fails without its own handling
  // still tells the person why, instead of failing silently.
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('$error\n$stack');
    appMessenger.currentState?.showSnackBar(
      SnackBar(content: Text(friendlyError(error))),
    );
    return true;
  };
  await initializeDateFormatting('en_IN');

  if (kUseFirebase) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (kUseEmulators) {
      await FirebaseAuth.instance.useAuthEmulator(kEmulatorHost, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(kEmulatorHost, 8080);
    }
  }
  // Small per-device settings (theme, visitor details). Holds all data only
  // in tests and offline demo builds.
  final store = await LocalStore.open();
  if (kDemoMode && !store.isSeeded) await Seed.run(store);

  runApp(
    ProviderScope(
      overrides: [localStoreProvider.overrideWithValue(store)],
      child: const SocietyApp(),
    ),
  );
}
