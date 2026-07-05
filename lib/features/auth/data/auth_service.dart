import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

class AuthService {
  AuthService({
    FirebaseAuth? firebaseAuth,
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  })  : _auth = firebaseAuth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<void> login({
    required String email,
    required String password,
  }) async {
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );
  }

  Future<void> sendPasswordResetEmail({
    required String email,
  }) async {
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
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );

    final user = credential.user;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-created',
        message: 'Account could not be created.',
      );
    }

    final uid = user.uid;
    final displayName = profileData['displayName'] as String;

    await user.updateDisplayName(displayName);

    final photoUrls = <String>[];

    for (var i = 0; i < profilePhotos.length; i++) {
      final file = profilePhotos[i];
      final ref = _storage.ref('users/$uid/photos/profile_$i.jpg');

      await ref.putFile(file);
      final url = await ref.getDownloadURL();
      photoUrls.add(url);
    }

    final mainPhotoUrl = photoUrls[mainPhotoIndex];

    final documentFrontUrl = await _uploadVerificationFile(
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

    final selfieWithDocumentUrl = await _uploadVerificationFile(
      uid: uid,
      file: selfieWithDocument,
      name: 'selfie_with_document.jpg',
    );

    final liveFaceCheckUrl = await _uploadVerificationFile(
      uid: uid,
      file: liveFaceCheck,
      name: 'live_face_check.jpg',
    );

    await _firestore.collection('users').doc(uid).set({
      ...profileData,
      'uid': uid,
      'email': email.trim(),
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
    });
  }

  Future<String> _uploadVerificationFile({
    required String uid,
    required File file,
    required String name,
  }) async {
    final ref = _storage.ref('idVerification/$uid/$name');
    await ref.putFile(file);
    return ref.getDownloadURL();
  }
}