import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/repositories/repository.dart';
import '../widgets/basics.dart';

/// A message a person can act on, for anything an action can throw.
String friendlyError(Object e) {
  if (e is AuthFailure) return e.message;
  if (e is StateError) return e.message;
  if (e is FirebaseException) {
    return switch (e.code) {
      'permission-denied' => 'You don’t have permission to do that.',
      'unavailable' || 'network-request-failed' =>
        'You’re offline. Check your connection and try again.',
      'not-found' => 'That no longer exists. It may have been deleted.',
      'resource-exhausted' => 'Too many requests. Wait a moment and try again.',
      'invalid-argument' => 'That is too large to save.',
      _ => e.message ?? 'Something went wrong (${e.code}).',
    };
  }
  final text = '$e';
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}

/// Runs [action]; on failure shows the reason and returns false.
Future<bool> guarded(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (e, st) {
    debugPrint('$e\n$st');
    if (context.mounted) Toast.show(context, friendlyError(e), error: true);
    return false;
  }
}
