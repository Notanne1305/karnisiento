import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:karnisiento/services/firestore_paths.dart';

/// Exception thrown by [AuthService] with a user-friendly message.
class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Manages Firebase Authentication state, sign-in, password reset, and sign-out.
class AuthService extends ChangeNotifier {
  final GoogleSignIn _googleSignIn = GoogleSignIn();
  bool _isLoading = false;

  bool get isLoading => _isLoading;

  /// Returns true once at least one Firebase app instance has been initialized.
  bool get isFirebaseConfigured => Firebase.apps.isNotEmpty;

  FirebaseAuth? get _auth =>
      isFirebaseConfigured ? FirebaseAuth.instance : null;

  /// Stream of authentication state changes; emits `null` when Firebase is not yet configured.
  Stream<User?> get authStateChanges {
    final auth = _auth;
    if (auth == null) {
      return Stream<User?>.value(null);
    }
    return auth.authStateChanges();
  }

  User? get currentUser => _auth?.currentUser;

  /// Returns the current user's display name or email.
  String? get currentUserDisplayName {
    final user = currentUser;
    return user?.displayName ?? user?.email;
  }

  /// Returns the current user's photo URL if available.
  String? get currentUserPhotoURL => currentUser?.photoURL;

  /// Creates an email-and-password account.
  Future<User> registerWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        'Firebase is not configured yet. Add google-services.json or firebase_options.dart to enable registration.',
      );
    }

    _setLoading(true);
    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthException('Registration failed. Please try again.');
      }
      await ensureUserProfile(user: user);
      await user.sendEmailVerification();
      return user;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    } finally {
      _setLoading(false);
    }
  }

  /// Signs in an authorized shop user using email and password.
  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        'Firebase is not configured yet. Add google-services.json or firebase_options.dart to enable sign-in.',
      );
    }

    _setLoading(true);
    try {
      await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await ensureUserProfile();
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    } finally {
      _setLoading(false);
    }
  }

  /// Sends a password-reset link to [email] via Firebase Authentication.
  Future<void> sendPasswordResetEmail({required String email}) async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        'Firebase is not configured yet. Add google-services.json or firebase_options.dart to enable password recovery.',
      );
    }

    _setLoading(true);
    try {
      await auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    } finally {
      _setLoading(false);
    }
  }

  bool get _supportsGoogleSignInPlugin =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  /// Signs in with Google and connects the account to Firebase Authentication.
  /// This method first signs out any existing Google/Firebase account to ensure the
  /// account selection picker appears when the user tries to sign in with a different account.
  Future<void> signInWithGoogle() async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        'Firebase is not configured yet. Add google-services.json or firebase_options.dart to enable sign-in.',
      );
    }

    _setLoading(true);
    try {
      if (kIsWeb) {
        await auth.signInWithPopup(GoogleAuthProvider());
        await ensureUserProfile();
        return;
      }

      if (!_supportsGoogleSignInPlugin) {
        throw const AuthException(
          'Google sign-in is only supported on Android, iOS, macOS, and Web.',
        );
      }

      // Sign out from Firebase Auth first to clear any existing user session
      await auth.signOut();

      // Sign out any existing Google account to force the account picker to appear
      // when the user tries to sign in with a different Google account
      try {
        await _googleSignIn.signOut();
      } on PlatformException catch (e) {
        debugPrint(
          'Google signOut error during signInWithGoogle: ${e.code}: ${e.message}',
        );
        // Continue even if sign-out fails; we'll still try to sign in
      }

      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        throw const AuthException('Google sign-in was canceled.');
      }

      final googleAuth = await googleUser.authentication;
      if (googleAuth.idToken == null && googleAuth.accessToken == null) {
        throw const AuthException(
          'Google did not return a valid sign-in credential. Please try again.',
        );
      }

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      await auth.signInWithCredential(credential);
      await ensureUserProfile();
    } on AuthException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      debugPrint('Google FirebaseAuthException(${e.code}): ${e.message}');
      throw AuthException(_mapFirebaseError(e, isGoogleSignIn: true));
    } on PlatformException catch (e) {
      debugPrint('Google PlatformException(${e.code}): ${e.message}');
      throw AuthException(_mapGooglePlatformError(e));
    } catch (e) {
      debugPrint('Google sign-in unexpected error: $e');
      throw const AuthException(
        'Google sign-in failed. Please check your connection and try again.',
      );
    } finally {
      _setLoading(false);
    }
  }

  /// Signs out the current user.
  Future<void> signOut() async {
    final auth = _auth;
    if (auth == null) return;
    if (_supportsGoogleSignInPlugin) {
      try {
        await _googleSignIn.signOut();
      } on PlatformException catch (e) {
        debugPrint('Google signOut error(${e.code}): ${e.message}');
      }
    }
    await auth.signOut();
  }

  Future<void> ensureUserProfile({User? user}) async {
    final signedInUser = user ?? currentUser;
    if (signedInUser == null || signedInUser.uid != currentUser?.uid) {
      throw StateError(
        'A matching signed-in user is required for the profile.',
      );
    }

    final paths = FirestorePaths();
    final profile = paths.profile();
    await paths.firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(profile);
      if (snapshot.exists) return;
      transaction.set(profile, {
        'displayName': signedInUser.displayName ?? '',
        'email': signedInUser.email ?? '',
        'businessName': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  void _setLoading(bool value) {
    if (_isLoading == value) return;
    _isLoading = value;
    notifyListeners();
  }

  String _mapGooglePlatformError(PlatformException e) {
    final details = '${e.code} ${e.message ?? ''}';
    if (e.code == 'sign_in_canceled') {
      return 'Google sign-in was canceled.';
    }
    if (e.code == 'network_error' || details.contains('ApiException: 7')) {
      return 'Network error during Google sign-in. Check your connection and try again.';
    }
    if (details.contains('ApiException: 10')) {
      return 'Google sign-in configuration error (SHA-1 or OAuth client mismatch). Rebuild the app and verify Firebase SHA-1.';
    }
    if (details.contains('ApiException: 12500')) {
      return 'Google sign-in failed to start. Check Google Play Services on the device and your Firebase OAuth configuration.';
    }
    if (e.message != null && e.message!.trim().isNotEmpty) {
      return 'Google sign-in failed: ${e.message!.trim()}';
    }
    return 'Google sign-in failed. Please check your connection and try again.';
  }

  String _mapFirebaseError(
    FirebaseAuthException e, {
    bool isGoogleSignIn = false,
  }) {
    switch (e.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'email-already-in-use':
        return 'An account already exists for this email address.';
      case 'account-exists-with-different-credential':
        return 'An account already exists with this email using a different sign-in method.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'operation-not-allowed':
        return isGoogleSignIn
            ? 'Google sign-in is not enabled in Firebase Authentication.'
            : 'Email/password accounts are not enabled in Firebase.';
      case 'user-disabled':
        return 'This user account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return isGoogleSignIn
            ? 'Google sign-in credential was rejected. Please try again.'
            : 'Incorrect email or password. Please try again.';
      case 'too-many-requests':
        return 'Too many failed attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. First sign-in requires an active connection.';
      default:
        return e.message ?? 'Authentication failed. Please try again.';
    }
  }
}
