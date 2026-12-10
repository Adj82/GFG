import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart' hide GoogleIdentity;

import '../repositories/repository.dart';

/// Firebase Auth. Members sign in with Google, limited to one email domain;
/// visitors who register for an event get a silent anonymous account.
///
/// Google's picker is not limited to one domain (some campus addresses are
/// personal Google accounts, which a hosted-domain hint would hide). Instead
/// `AuthActions.completeSignIn` signs out any other address, and the
/// Firestore rules refuse any token whose verified email is outside it.
///
/// Anonymous (visitor) accounts never count as a signed-in member:
/// [currentUserId] and [watchUserId] report them as signed out.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;
  var _initialised = false;

  static String? _memberUid(User? u) =>
      u == null || u.isAnonymous ? null : u.uid;

  @override
  String? get currentUserId => _memberUid(_auth.currentUser);

  @override
  String? get currentEmail {
    final u = _auth.currentUser;
    return u == null || u.isAnonymous ? null : u.email?.toLowerCase();
  }

  @override
  String? get currentName {
    final u = _auth.currentUser;
    return u == null || u.isAnonymous ? null : u.displayName;
  }

  @override
  Stream<String?> watchUserId() =>
      _auth.authStateChanges().map(_memberUid).distinct();

  @override
  Future<String> guestId() async {
    final u = _auth.currentUser;
    if (u != null) return u.uid;
    try {
      final cred = await _auth.signInAnonymously();
      return cred.user!.uid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'operation-not-allowed' ||
          e.code == 'admin-restricted-operation') {
        throw const AuthFailure(
          'Visitor sign-ups are switched off. The chapter needs to enable '
          'Anonymous sign-in in Firebase.',
        );
      }
      throw AuthFailure(e.message ?? 'Could not start a visitor session.');
    }
  }

  @override
  String? get currentGuestId => _auth.currentUser?.uid;

  @override
  Future<void> signInWithGoogle({
    required String allowedDomain,
    String? simulatedEmail,
  }) async {
    try {
      if (kIsWeb) {
        final provider = GoogleAuthProvider()
          ..setCustomParameters({'prompt': 'select_account'});
        try {
          await _auth.signInWithPopup(provider);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'popup-blocked') {
            // Browser blocked the popup: go via a full-page redirect. The page
            // reloads signed in and AuthActions.completeSignIn finishes up.
            await _auth.signInWithRedirect(provider);
            return;
          }
          rethrow;
        }
      } else {
        if (!_initialised) {
          await GoogleSignIn.instance.initialize();
          _initialised = true;
        }
        final account = await GoogleSignIn.instance.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) {
          throw const AuthFailure('Google did not return a sign-in token.');
        }
        await _auth.signInWithCredential(
          GoogleAuthProvider.credential(idToken: idToken),
        );
      }
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthFailure('Sign-in was cancelled.');
      }
      throw AuthFailure(e.description ?? 'Google sign-in failed.');
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(switch (e.code) {
        'popup-closed-by-user' ||
        'cancelled-popup-request' => 'Sign-in was cancelled.',
        'unauthorized-domain' =>
          'This web address is not authorised for sign-in. Add it in '
              'Firebase → Authentication → Settings → Authorised domains.',
        'network-request-failed' => 'No connection. Check your internet.',
        _ => e.message ?? 'Google sign-in failed.',
      });
    }
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Never signed in through the native flow.
      }
    }
    await _auth.signOut();
  }
}
