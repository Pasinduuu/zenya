import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

class AuthService {
  AuthService({
    FirebaseAuth? firebaseAuth,
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  }) : _auth = firebaseAuth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<void> login({required String email, required String password}) async {
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );
  }

  Future<UserCredential> signUpWithGoogle() async {
    final GoogleSignInAccount googleUser = await GoogleSignIn.instance
        .authenticate();

    final GoogleSignInAuthentication googleAuth = googleUser.authentication;

    final OAuthCredential credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
    );

    return _auth.signInWithCredential(credential);
  }

  Future<UserCredential> signUpWithApple() async {
    final AuthorizationCredentialAppleID appleCredential =
        await SignInWithApple.getAppleIDCredential(
          scopes: <AppleIDAuthorizationScopes>[
            AppleIDAuthorizationScopes.email,
            AppleIDAuthorizationScopes.fullName,
          ],
        );

    final OAuthCredential credential = OAuthProvider('apple.com').credential(
      idToken: appleCredential.identityToken,
      accessToken: appleCredential.authorizationCode,
    );

    return _auth.signInWithCredential(credential);
  }

  Future<void> sendPasswordResetEmail({required String email}) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> logout() async {
    await _auth.signOut();
  }

  Future<void> registerFullProfile({
    required String email,
    required String password,
    required Map<String, dynamic> profileData,
    required List<File> profilePhotos,
    required int mainPhotoIndex,
    required File documentFront,
    File? documentBack,
    required File selfieWithDocument,
    required File liveFaceCheck,
    bool useCurrentAuthenticatedUser = false,
  }) async {
    User? user;

    if (useCurrentAuthenticatedUser) {
      user = _auth.currentUser;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'social-user-not-authenticated',
          message: 'Social authentication session was not found.',
        );
      }
    } else {
      final UserCredential credential = await _auth
          .createUserWithEmailAndPassword(
            email: email.trim(),
            password: password.trim(),
          );

      user = credential.user;
    }

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-created',
        message: 'Account could not be created.',
      );
    }

    final String uid = user.uid;
    final String displayName = profileData['displayName'] as String;

    await user.updateDisplayName(displayName);

    final List<String> photoUrls = <String>[];

    for (var i = 0; i < profilePhotos.length; i++) {
      final File file = profilePhotos[i];

      final Reference ref = _storage.ref('users/$uid/photos/profile_$i.jpg');

      await ref.putFile(file);

      final String url = await ref.getDownloadURL();

      photoUrls.add(url);
    }

    final String mainPhotoUrl = photoUrls[mainPhotoIndex];

    final String documentFrontUrl = await _uploadVerificationFile(
      uid: uid,
      file: documentFront,
      name: 'document_front.jpg',
    );

    String documentBackUrl = '';

    if (documentBack != null) {
      documentBackUrl = await _uploadVerificationFile(
        uid: uid,
        file: documentBack,
        name: 'document_back.jpg',
      );
    }

    final String selfieWithDocumentUrl = await _uploadVerificationFile(
      uid: uid,
      file: selfieWithDocument,
      name: 'selfie_with_document.jpg',
    );

    final String liveFaceCheckUrl = await _uploadVerificationFile(
      uid: uid,
      file: liveFaceCheck,
      name: 'live_face_check.jpg',
    );

    await _firestore.collection('users').doc(uid).set(<String, dynamic>{
      ...profileData,
      'uid': uid,
      'email': user.email ?? email.trim(),
      'photos': photoUrls,
      'photoUrls': photoUrls,
      'mainPhotoUrl': mainPhotoUrl,
      'photoUrl': mainPhotoUrl,
      'documentFrontUrl': documentFrontUrl,
      'documentBackUrl': documentBackUrl,
      'selfieUrl': selfieWithDocumentUrl,
      'selfieWithDocumentUrl': selfieWithDocumentUrl,
      'liveFaceCheckUrl': liveFaceCheckUrl,
      'verified': false,
      'isVerified': false,
      'idVerificationCompleted': false,
      'verificationStatus': 'pending',
      'faceCheckStatus': 'pending',
      'faceCheckCompleted': false,
      'verificationSubmittedAt': FieldValue.serverTimestamp(),
      'subscriptionTier': 'free',
      'premiumTier': 'free',
      'premium': false,
      'isPremium': false,
      'dailyLikesUsed': 0,
      'remainingLikes': 10,
      'online': true,
      'isOnline': true,
      'isHidden': false,
      'isIncognito': false,
      'pushNotificationsEnabled': false,
      'profileViews': 0,
      'messagesSent': 0,
      'messagesReceived': 0,
      'blockedUserIds': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<String> _uploadVerificationFile({
    required String uid,
    required File file,
    required String name,
  }) async {
    final Reference ref = _storage.ref('idVerification/$uid/$name');

    await ref.putFile(file);

    return ref.getDownloadURL();
  }
}
