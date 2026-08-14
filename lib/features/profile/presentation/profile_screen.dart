import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/yezor_theme.dart';
import '../../../shared/ui/yezor_components.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const Color background = YezorColors.background;
  static const Color card = YezorColors.card;
  static const Color border = YezorColors.border;
  static const Color secondary = YezorColors.secondary;
  static const Color muted = YezorColors.textMuted;
  static const Color danger = YezorColors.danger;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _picker = ImagePicker();

  bool _loading = true;
  bool _saving = false;
  bool _loggingOut = false;
  bool _uploadingPhoto = false;

  Map<String, dynamic>? _profile;
  List<String> _photos = <String>[];
  List<Map<String, dynamic>> _wallPosts = <Map<String, dynamic>>[];

  int _profileViews = 0;
  int _messagesSent = 0;
  int _messagesReceived = 0;

  final Map<String, TextEditingController> _controllers = {};

  static const Map<String, List<String>> dropdownOptions = {
    'gender': [
      'Male',
      'Female',
      'Trans Male',
      'Trans Female',
      'Non-Binary',
      'Couple',
      'Other',
    ],
    'sexuality': [
      'Straight',
      'Gay',
      'Lesbian',
      'Bisexual',
      'Pansexual',
      'Asexual',
      'Queer',
      'Other',
    ],
    'relationshipStatus': [
      'Single',
      'Dating',
      'Married',
      'Open Relationship',
      'Polyamorous',
      'Complicated',
    ],
    'lookingFor': [
      'Friends',
      'Dating',
      'Kinky Dates',
      'Long-term Relationship',
      'Casual',
      'NSA',
      'BDSM Lovers',
    ],
    'desires': [
      'Dominant',
      'Submissive',
      'Switch',
      'Brat',
      'Rigger',
      'Rope Bunny',
      'Exhibitionist',
      'Voyeur',
      'Roleplay',
      'All-Rounder',
    ],
    'interests': [
      'Women',
      'Men',
      'Couples',
      'Trans',
      'Friends',
      'Dating',
      'Travel',
      'Gaming',
      'Fitness',
      'Music',
      'Food',
      'Nightlife',
      'Kink community',
      'Events',
    ],
    'languages': [
      'English',
      'Sinhala',
      'Tamil',
      'Hindi',
      'Arabic',
      'French',
      'Spanish',
      'Other',
    ],
    'religion': [
      'Buddhist',
      'Christian',
      'Hindu',
      'Muslim',
      'Catholic',
      'Atheist',
      'Other',
      'Prefer not to say',
    ],
    'education': [
      'High School',
      'Diploma',
      'Bachelor Degree',
      'Master Degree',
      'PhD',
      'Other',
    ],
    'country': [
      'Sri Lanka',
      'Australia',
      'United States',
      'United Kingdom',
      'Canada',
      'India',
      'Other',
    ],
    'roles': [
      'Dominant',
      'Submissive',
      'Switch',
      'Brat',
      'Rigger',
      'Rope Bunny',
      'Exhibitionist',
      'Voyeur',
      'All-Rounder',
    ],
    'height': [
      '150 cm',
      '155 cm',
      '160 cm',
      '165 cm',
      '170 cm',
      '175 cm',
      '180 cm',
      '185 cm',
      '190 cm',
      '195 cm',
      '200 cm',
    ],
    'weight': [
      '50 kg',
      '55 kg',
      '60 kg',
      '65 kg',
      '70 kg',
      '75 kg',
      '80 kg',
      '85 kg',
      '90 kg',
      '95 kg',
      '100 kg',
      '110 kg+',
    ],
    'beard': [
      'No beard',
      'Light beard',
      'Full beard',
      'Moustache',
      'Clean shaved',
    ],
    'orientation': [
      'Straight',
      'Gay',
      'Lesbian',
      'Bisexual',
      'Pansexual',
      'Asexual',
      'Queer',
      'Other',
    ],
    'zodiac': [
      'Aries',
      'Taurus',
      'Gemini',
      'Cancer',
      'Leo',
      'Virgo',
      'Libra',
      'Scorpio',
      'Sagittarius',
      'Capricorn',
      'Aquarius',
      'Pisces',
    ],
  };

  static const Set<String> multiSelectFields = {
    'sexuality',
    'lookingFor',
    'desires',
    'interests',
    'languages',
    'roles',
  };

  static const List<String> editableFields = [
    'displayName',
    'firstName',
    'middleName',
    'lastName',
    'phone',
    'dob',
    'age',
    'gender',
    'sexuality',
    'relationshipStatus',
    'lookingFor',
    'desires',
    'interests',
    'languages',
    'religion',
    'education',
    'city',
    'country',
    'bio',
    'limits',
    'roles',
    'height',
    'weight',
    'beard',
    'orientation',
    'zodiac',
  ];

  String get _uid => _auth.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();

    for (final field in editableFields) {
      _controllers[field] = TextEditingController();
    }

    _loadProfile();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }

    super.dispose();
  }

  Future<void> _loadProfile() async {
    debugPrint('YEZOR PROFILE: current user = ${_auth.currentUser?.email}');
    debugPrint('YEZOR PROFILE: uid = $_uid');

    if (_uid.isEmpty) {
      debugPrint('YEZOR PROFILE ERROR: Firebase currentUser is null.');
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }

    try {
      if (mounted) {
        setState(() => _loading = true);
      }

      debugPrint('YEZOR PROFILE: requesting users/$_uid');

      final userSnapshot = await _db
          .collection('users')
          .doc(_uid)
          .get(const GetOptions(source: Source.server))
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              throw TimeoutException(
                'Firestore did not respond within 15 seconds.',
              );
            },
          );

      debugPrint('YEZOR PROFILE: document exists = ${userSnapshot.exists}');
      debugPrint('YEZOR PROFILE: document data = ${userSnapshot.data()}');

      if (!userSnapshot.exists) {
        debugPrint('YEZOR PROFILE ERROR: users/$_uid does not exist.');
        if (mounted) {
          setState(() => _loading = false);
        }
        return;
      }

      final data = userSnapshot.data() ?? <String, dynamic>{};
      final personalDetails = _asMap(data['personalDetails']);

      _profile = <String, dynamic>{'id': userSnapshot.id, ...data};

      _photos = _extractPhotos(data);

      _setController(
        'displayName',
        _firstText([data['displayName'], data['fullName']]),
      );
      _setController('firstName', _text(data['firstName']));
      _setController('middleName', _text(data['middleName']));
      _setController('lastName', _text(data['lastName']));
      _setController('phone', _text(data['phone']));
      _setController('dob', _firstText([data['dob'], data['dateOfBirth']]));
      _setController('age', _text(data['age']));
      _setController(
        'gender',
        _firstText([data['gender'], personalDetails['gender']]),
      );
      _setController(
        'sexuality',
        _toText(
          data['sexuality'] ??
              data['orientation'] ??
              personalDetails['orientation'],
        ),
      );
      _setController(
        'relationshipStatus',
        _firstText([
          data['relationshipStatus'],
          data['relationshipType'],
          personalDetails['relationshipStatus'],
        ]),
      );
      _setController('lookingFor', _toText(data['lookingFor']));
      _setController('desires', _toText(data['desires']));
      _setController('interests', _toText(data['interests']));
      _setController(
        'languages',
        _toText(data['languages'] ?? personalDetails['languages']),
      );
      _setController(
        'religion',
        _firstText([data['religion'], personalDetails['religion']]),
      );
      _setController(
        'education',
        _firstText([data['education'], personalDetails['education']]),
      );
      _setController(
        'city',
        _firstText([data['city'], _asMap(data['location'])['city']]),
      );
      _setController(
        'country',
        _firstText([data['country'], _asMap(data['location'])['country']]),
      );
      _setController('bio', _firstText([data['bio'], data['about']]));
      _setController('limits', _text(data['limits']));
      _setController('roles', _toText(data['roles'] ?? data['bdsmRoles']));
      _setController(
        'height',
        _firstText([data['height'], personalDetails['height']]),
      );
      _setController(
        'weight',
        _firstText([data['weight'], personalDetails['weight']]),
      );
      _setController(
        'beard',
        _firstText([data['beard'], personalDetails['beard']]),
      );
      _setController(
        'orientation',
        _firstText([
          data['orientation'],
          personalDetails['orientation'],
          _toText(data['sexuality']),
        ]),
      );
      _setController(
        'zodiac',
        _firstText([data['zodiac'], personalDetails['zodiac']]),
      );

      await Future.wait([
        _loadWallPosts(),
        _loadProfileViews(),
        _loadMessageStats(),
      ]);
    } catch (error) {
      _showMessage('Profile error: $error');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadWallPosts() async {
    try {
      final snapshot = await _db
          .collection('wallPosts')
          .where('userId', isEqualTo: _uid)
          .get();

      final posts = snapshot.docs.map((document) {
        return <String, dynamic>{'id': document.id, ...document.data()};
      }).toList();

      posts.sort((first, second) {
        return _timestampMilliseconds(
          second['createdAt'],
        ).compareTo(_timestampMilliseconds(first['createdAt']));
      });

      if (mounted) {
        setState(() => _wallPosts = posts);
      }
    } catch (_) {}
  }

  Future<void> _loadProfileViews() async {
    try {
      final snapshot = await _db
          .collection('profileViews')
          .where('profileUserId', isEqualTo: _uid)
          .get();

      if (mounted) {
        setState(() => _profileViews = snapshot.docs.length);
      }
    } catch (_) {}
  }

  Future<void> _loadMessageStats() async {
    if (_uid.isEmpty) return;

    try {
      QuerySnapshot<Map<String, dynamic>> chatsSnapshot;

      try {
        chatsSnapshot = await _db
            .collection('chats')
            .where('users', arrayContains: _uid)
            .limit(50)
            .get();
      } catch (_) {
        chatsSnapshot = await _db
            .collection('chats')
            .where('participants', arrayContains: _uid)
            .limit(50)
            .get();
      }

      final List<Future<Map<String, int>>> statRequests = chatsSnapshot.docs
          .map((chat) async {
            try {
              final QuerySnapshot<Map<String, dynamic>> messages = await chat
                  .reference
                  .collection('messages')
                  .orderBy('createdAt', descending: true)
                  .limit(250)
                  .get();

              int sent = 0;
              int received = 0;

              for (final messageDocument in messages.docs) {
                final Map<String, dynamic> message = messageDocument.data();

                final String senderId = _firstText([
                  message['senderId'],
                  message['senderUid'],
                ]);

                final String receiverId = _firstText([
                  message['receiverId'],
                  message['receiverUid'],
                ]);

                if (senderId == _uid) {
                  sent++;
                }

                if (receiverId == _uid) {
                  received++;
                }
              }

              return <String, int>{'sent': sent, 'received': received};
            } catch (_) {
              return <String, int>{'sent': 0, 'received': 0};
            }
          })
          .toList();

      final List<Map<String, int>> results = await Future.wait(statRequests);

      int sent = 0;
      int received = 0;

      for (final Map<String, int> result in results) {
        sent += result['sent'] ?? 0;
        received += result['received'] ?? 0;
      }

      if (!mounted) return;

      setState(() {
        _messagesSent = sent;
        _messagesReceived = received;
      });
    } catch (_) {
      // Message insights are supplementary.
      // A statistics failure must never block Profile.
    }
  }

  Future<void> _pickAndUploadProfilePhoto({
    required void Function(void Function()) setModalState,
  }) async {
    if (_uid.isEmpty) {
      _showMessage('You must be logged in to upload photos.');
      return;
    }

    if (_uploadingPhoto) return;

    if (_photos.length >= 6) {
      _showMessage('You can upload up to 6 photos.');
      return;
    }

    XFile? picked;

    try {
      debugPrint('PROFILE PHOTO: opening image picker');

      picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (picked == null) {
        debugPrint('PROFILE PHOTO: picker cancelled');
        return;
      }

      debugPrint('PROFILE PHOTO: selected ${picked.path}');

      final File file = File(picked.path);

      if (!await file.exists()) {
        debugPrint('PROFILE PHOTO: selected file does not exist');
        _showMessage('Unable to read the selected photo.');
        return;
      }

      final int fileSize = await file.length();

      debugPrint('PROFILE PHOTO: file size $fileSize');

      if (fileSize <= 0) {
        _showMessage('Selected photo is empty.');
        return;
      }

      if (!mounted) return;

      setState(() {
        _uploadingPhoto = true;
      });

      setModalState(() {});

      final String photoId = DateTime.now().millisecondsSinceEpoch.toString();

      final String storagePath = 'users/$_uid/photos/profile_edit_$photoId.jpg';

      debugPrint('PROFILE PHOTO: uploading to $storagePath');

      final Reference ref = _storage.ref(storagePath);

      final UploadTask task = ref.putFile(
        file,
        SettableMetadata(
          contentType: 'image/jpeg',
          customMetadata: <String, String>{
            'uid': _uid,
            'source': 'profile_edit',
          },
        ),
      );

      final TaskSnapshot snapshot = await task;

      debugPrint('PROFILE PHOTO: upload state ${snapshot.state}');

      if (snapshot.state != TaskState.success) {
        throw FirebaseException(
          plugin: 'firebase_storage',
          code: 'upload-not-successful',
          message: 'Profile photo upload did not complete.',
        );
      }

      final String url = await ref.getDownloadURL();

      debugPrint('PROFILE PHOTO: download url $url');

      final List<String> updatedPhotos = <String>[
        ..._photos.where((String photo) => photo.trim().isNotEmpty),
        url,
      ];

      final String mainPhoto = _photos.isEmpty ? url : _photos.first;

      await _db.collection('users').doc(_uid).set(<String, dynamic>{
        'photos': updatedPhotos,
        'mainPhotoUrl': mainPhoto,
        'photoUrl': mainPhoto,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;

      setState(() {
        _photos = updatedPhotos;

        _profile = <String, dynamic>{
          ...?_profile,
          'photos': updatedPhotos,
          'mainPhotoUrl': mainPhoto,
          'photoUrl': mainPhoto,
        };
      });

      setModalState(() {});

      _showMessage('Photo uploaded successfully.');

      debugPrint('PROFILE PHOTO: upload completed successfully');
    } on FirebaseException catch (error, stackTrace) {
      debugPrint('PROFILE PHOTO FIREBASE ERROR: ${error.code}');

      debugPrint('PROFILE PHOTO FIREBASE MESSAGE: ${error.message}');

      debugPrint('PROFILE PHOTO FIREBASE STACK: $stackTrace');

      _showMessage('Upload failed: ${error.code}');
    } catch (error, stackTrace) {
      debugPrint('PROFILE PHOTO UNKNOWN ERROR: $error');

      debugPrint('PROFILE PHOTO UNKNOWN STACK: $stackTrace');

      _showMessage('Unable to upload the selected photo.');
    } finally {
      if (mounted) {
        setState(() {
          _uploadingPhoto = false;
        });

        setModalState(() {});
      }
    }
  }

  Future<void> _setMainProfilePhoto({
    required String url,
    required void Function(void Function()) setModalState,
  }) async {
    if (_uid.isEmpty) return;

    try {
      final updatedPhotos = <String>[
        url,
        ..._photos.where((photo) => photo != url),
      ];

      await _db.collection('users').doc(_uid).set({
        'photos': updatedPhotos,
        'mainPhotoUrl': url,
        'photoUrl': url,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;

      setState(() {
        _photos = updatedPhotos;
        _profile = {
          ...?_profile,
          'photos': updatedPhotos,
          'mainPhotoUrl': url,
          'photoUrl': url,
        };
      });

      setModalState(() {});
      _showMessage('Main photo updated.');
    } catch (error) {
      _showMessage('Could not update main photo.');
    }
  }

  Future<void> _deleteProfilePhotoFromStorage(String url) async {
    final String cleanUrl = url.trim();

    if (cleanUrl.isEmpty) return;

    try {
      await _storage.refFromURL(cleanUrl).delete();
    } catch (_) {
      // Do not block profile cleanup if the file is already deleted,
      // the URL is external, or Storage denies the delete.
    }
  }

  Future<void> _removeProfilePhoto({
    required String url,
    required void Function(void Function()) setModalState,
  }) async {
    if (_uid.isEmpty) return;

    if (_photos.length <= 1) {
      _showMessage('You need at least one profile photo.');
      return;
    }

    try {
      final updatedPhotos = _photos.where((photo) => photo != url).toList();
      final newMainPhoto = updatedPhotos.isEmpty ? '' : updatedPhotos.first;

      await _db.collection('users').doc(_uid).set({
        'photos': updatedPhotos,
        'mainPhotoUrl': newMainPhoto,
        'photoUrl': newMainPhoto,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await _deleteProfilePhotoFromStorage(url);

      if (!mounted) return;

      setState(() {
        _photos = updatedPhotos;
        _profile = {
          ...?_profile,
          'photos': updatedPhotos,
          'mainPhotoUrl': newMainPhoto,
          'photoUrl': newMainPhoto,
        };
      });

      setModalState(() {});
      _showMessage('Photo removed.');
    } catch (error) {
      _showMessage('Could not remove photo.');
    }
  }

  Future<void> _saveProfile() async {
    if (_uid.isEmpty || _saving) {
      return;
    }

    try {
      setState(() => _saving = true);

      final firstName = _value('firstName');
      final middleName = _value('middleName');
      final lastName = _value('lastName');

      final fullName = [
        firstName,
        middleName,
        lastName,
      ].where((value) => value.isNotEmpty).join(' ');

      final age = int.tryParse(_value('age'));

      await _db.collection('users').doc(_uid).set({
        'displayName': _value('displayName').isEmpty
            ? fullName
            : _value('displayName'),
        'firstName': firstName,
        'middleName': middleName,
        'lastName': lastName,
        'fullName': fullName,
        'phone': _value('phone'),
        'dob': _value('dob'),
        'age': age ?? '',
        'gender': _value('gender'),
        'sexuality': _toArray(_value('sexuality')),
        'relationshipStatus': _value('relationshipStatus'),
        'relationshipType': _value('relationshipStatus'),
        'lookingFor': _toArray(_value('lookingFor')),
        'desires': _toArray(_value('desires')),
        'interests': _toArray(_value('interests')),
        'languages': _toArray(_value('languages')),
        'religion': _value('religion'),
        'education': _value('education'),
        'city': _value('city'),
        'country': _value('country'),
        'location': {'city': _value('city'), 'country': _value('country')},
        'bio': _value('bio'),
        'about': _value('bio'),
        'limits': _value('limits'),
        'roles': _toArray(_value('roles')),
        'bdsmRoles': _toArray(_value('roles')),
        'height': _value('height'),
        'weight': _value('weight'),
        'beard': _value('beard'),
        'orientation': _value('orientation'),
        'zodiac': _value('zodiac'),
        'personalDetails': {
          'gender': _value('gender'),
          'relationshipStatus': _value('relationshipStatus'),
          'height': _value('height'),
          'weight': _value('weight'),
          'beard': _value('beard'),
          'orientation': _value('orientation'),
          'languages': _toArray(_value('languages')),
          'zodiac': _value('zodiac'),
          'religion': _value('religion'),
          'education': _value('education'),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;

      Navigator.of(context).pop();

      _showMessage('Profile updated');

      await _loadProfile();
    } catch (error) {
      _showMessage('Save failed: $error');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _logout() async {
    if (_loggingOut) return;

    try {
      setState(() => _loggingOut = true);

      await _auth.signOut();

      if (!mounted) return;

      Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
    } catch (error) {
      _showMessage('Logout failed: $error');
    } finally {
      if (mounted) {
        setState(() => _loggingOut = false);
      }
    }
  }

  void _openEditProfile() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.92,
              minChildSize: 0.65,
              maxChildSize: 0.96,
              expand: false,
              builder: (context, scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(34),
                    ),
                    border: Border.fromBorderSide(
                      BorderSide(color: YezorColors.border),
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 46,
                        height: 5,
                        margin: const EdgeInsets.only(top: 12),
                        decoration: BoxDecoration(
                          color: YezorColors.border,
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(22, 20, 22, 32),
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Edit Profile',
                                        style: TextStyle(
                                          color: YezorColors.text,
                                          fontSize: 25,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      SizedBox(height: 5),
                                      Text(
                                        'Keep your profile updated for better matches.',
                                        style: TextStyle(
                                          color: YezorColors.textMuted,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      Navigator.of(sheetContext).pop(),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    color: YezorColors.text,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            _buildEditPhotoManager(setModalState),
                            const SizedBox(height: 24),

                            for (final field in editableFields)
                              _buildEditField(field, setModalState),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 56,
                              child: FilledButton(
                                onPressed: _saving ? null : _saveProfile,
                                style: FilledButton.styleFrom(
                                  backgroundColor: YezorColors.secondary,
                                  foregroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(17),
                                  ),
                                ),
                                child: _saving
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.black,
                                        ),
                                      )
                                    : const Text(
                                        'Save Changes',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildEditPhotoManager(void Function(void Function()) setModalState) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: YezorColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: YezorColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Profile Photos',
            style: TextStyle(
              color: YezorColors.text,
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Add up to 6 photos. Your main photo appears first on Discover.',
            style: TextStyle(
              color: YezorColors.textMuted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 126,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _photos.length + (_photos.length < 6 ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                if (index == _photos.length) {
                  return GestureDetector(
                    onTap: _uploadingPhoto
                        ? null
                        : () => _pickAndUploadProfilePhoto(
                            setModalState: setModalState,
                          ),
                    child: Container(
                      width: 104,
                      height: 124,
                      decoration: BoxDecoration(
                        color: YezorColors.background,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: YezorColors.primary,
                          width: 1.4,
                        ),
                      ),
                      child: _uploadingPhoto
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: YezorColors.primary,
                                strokeWidth: 2,
                              ),
                            )
                          : const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.add_photo_alternate_rounded,
                                  color: YezorColors.primary,
                                  size: 30,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'Add',
                                  style: TextStyle(
                                    color: YezorColors.primary,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  );
                }

                final photo = _photos[index];
                final isMain = index == 0;

                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.network(
                        photo,
                        width: 104,
                        height: 124,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isMain
                                ? YezorColors.primary
                                : YezorColors.border,
                            width: isMain ? 2 : 1,
                          ),
                        ),
                      ),
                    ),
                    if (isMain)
                      Positioned(
                        left: 7,
                        top: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: YezorColors.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Main',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 6,
                      top: 6,
                      child: GestureDetector(
                        onTap: () => _removeProfilePhoto(
                          url: photo,
                          setModalState: setModalState,
                        ),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.58),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: YezorColors.text,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                    if (!isMain)
                      Positioned(
                        left: 7,
                        right: 7,
                        bottom: 7,
                        child: GestureDetector(
                          onTap: () => _setMainProfilePhoto(
                            url: photo,
                            setModalState: setModalState,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.62),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Set main',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: YezorColors.text,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditField(
    String key,
    void Function(void Function()) setModalState,
  ) {
    final options = dropdownOptions[key];

    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _labelFromKey(key),
            style: const TextStyle(
              color: YezorColors.text,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          if (options == null)
            TextField(
              controller: _controllers[key],
              minLines: key == 'bio' || key == 'limits' ? 4 : 1,
              maxLines: key == 'bio' || key == 'limits' ? 6 : 1,
              keyboardType: key == 'age' || key == 'phone'
                  ? TextInputType.number
                  : TextInputType.text,
              style: const TextStyle(color: YezorColors.text),
              decoration: _inputDecoration(_labelFromKey(key)),
            )
          else
            InkWell(
              onTap: () => _openSelectionSheet(
                key: key,
                options: options,
                setParentModalState: setModalState,
              ),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 15,
                ),
                decoration: BoxDecoration(
                  color: YezorColors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: YezorColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _value(key).isEmpty
                            ? 'Select ${_labelFromKey(key)}'
                            : _value(key),
                        style: TextStyle(
                          color: _value(key).isEmpty ? muted : YezorColors.text,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: YezorColors.secondary,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openSelectionSheet({
    required String key,
    required List<String> options,
    required void Function(void Function()) setParentModalState,
  }) async {
    var selected = _toArray(_value(key));

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: YezorColors.surface,
      isScrollControlled: true,
      builder: (selectionContext) {
        return StatefulBuilder(
          builder: (context, setSelectionState) {
            return SafeArea(
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.72,
                ),
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Select ${_labelFromKey(key)}',
                            style: const TextStyle(
                              color: YezorColors.text,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(selectionContext).pop(),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: YezorColors.text,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: options.length,
                        itemBuilder: (context, index) {
                          final option = options[index];

                          final isSelected = multiSelectFields.contains(key)
                              ? selected.contains(option)
                              : _value(key) == option;

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: InkWell(
                              onTap: () {
                                if (multiSelectFields.contains(key)) {
                                  setSelectionState(() {
                                    if (selected.contains(option)) {
                                      selected.remove(option);
                                    } else {
                                      selected.add(option);
                                    }
                                  });

                                  _controllers[key]!.text = selected.join(', ');

                                  setParentModalState(() {});
                                } else {
                                  _controllers[key]!.text = option;

                                  setParentModalState(() {});

                                  Navigator.of(selectionContext).pop();
                                }
                              },
                              borderRadius: BorderRadius.circular(13),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                  vertical: 15,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected ? secondary : card,
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: isSelected ? secondary : border,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        option,
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.black
                                              : YezorColors.text,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(
                                        Icons.check_rounded,
                                        color: Colors.black,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    if (multiSelectFields.contains(key))
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            onPressed: () =>
                                Navigator.of(selectionContext).pop(),
                            style: FilledButton.styleFrom(
                              backgroundColor: YezorColors.secondary,
                              foregroundColor: Colors.black,
                            ),
                            child: const Text(
                              'Done',
                              style: TextStyle(fontWeight: FontWeight.w900),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: YezorColors.textMuted),
      filled: true,
      fillColor: card,
      contentPadding: const EdgeInsets.all(14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YezorColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YezorColors.primary),
      ),
    );
  }

  List<String> _extractPhotos(Map<String, dynamic> user) {
    final photos = <String>[];

    void addPhoto(dynamic value) {
      final photo = _text(value);

      if (photo.isNotEmpty && !photos.contains(photo)) {
        photos.add(photo);
      }
    }

    addPhoto(user['mainPhotoUrl']);
    addPhoto(user['photoUrl']);

    final rawPhotos = user['photos'];

    if (rawPhotos is Iterable) {
      for (final photo in rawPhotos) {
        if (photo is String) {
          addPhoto(photo);
          continue;
        }

        if (photo is Map) {
          addPhoto(photo['photoUrl'] ?? photo['url'] ?? photo['uri']);
        }
      }
    }

    return photos;
  }

  bool get _verified {
    return _profile?['verified'] == true ||
        _profile?['idVerificationCompleted'] == true ||
        _text(_profile?['verificationStatus']).toLowerCase() == 'approved';
  }

  String get _displayName {
    return _firstText([
      _profile?['displayName'],
      _profile?['fullName'],
      _profile?['firstName'],
      'User',
    ]);
  }

  String get _mainPhoto {
    return _photos.isEmpty ? '' : _photos.first;
  }

  String get _metaText {
    final personalDetails = _asMap(_profile?['personalDetails']);

    final gender = _firstText([
      _profile?['gender'],
      personalDetails['gender'],
      'User',
    ]);

    final age = _firstText([_profile?['age'], '?']);

    final city = _firstText([
      _profile?['city'],
      _asMap(_profile?['location'])['city'],
      'Nearby',
    ]);

    return '$gender • $age y.o. • $city';
  }

  bool _hasRealItems(dynamic value) {
    return _displayArray(
      value,
    ).where((item) => item.trim().isNotEmpty && item != 'Not added').isNotEmpty;
  }

  double get _profileCompletion {
    var completed = 0;
    const total = 8;

    if (_displayName.trim().isNotEmpty &&
        _displayName.toLowerCase() != 'user') {
      completed++;
    }
    if (_photos.isNotEmpty) completed++;
    if (_firstText([_profile?['bio'], _profile?['about']]).isNotEmpty) {
      completed++;
    }
    if (_hasRealItems(_profile?['roles'] ?? _profile?['bdsmRoles'])) {
      completed++;
    }
    if (_hasRealItems(_profile?['interests'])) completed++;
    if (_hasRealItems(_profile?['lookingFor'])) completed++;
    if (_firstText([_profile?['city']]).isNotEmpty) completed++;
    if (_verified) completed++;

    return completed / total;
  }

  Widget _modernHero() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Profile', style: YezorText.pageTitle),
              ),
              YezorIconButton(
                icon: Icons.settings_outlined,
                onTap: _openEditProfile,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            height: 500,
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: YezorColors.surfaceElevated,
              borderRadius: BorderRadius.circular(YezorRadius.xl),
              boxShadow: YezorShadows.card,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_mainPhoto.isNotEmpty)
                  Image.network(
                    _mainPhoto,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _heroInitial(),
                  )
                else
                  _heroInitial(),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Color(0x22000000),
                        Color(0xBB000000),
                      ],
                      stops: [0.45, 0.68, 1],
                    ),
                  ),
                ),
                Positioned(
                  top: 16,
                  right: 16,
                  child: GestureDetector(
                    onTap: _openEditProfile,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        shape: BoxShape.circle,
                        boxShadow: YezorShadows.soft,
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        color: YezorColors.primary,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 22,
                  right: 22,
                  bottom: 22,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _displayName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 31,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.7,
                              ),
                            ),
                          ),
                          if (_verified) ...[
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.verified_rounded,
                              color: YezorColors.verified,
                              size: 24,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _metaText,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 18),
                      YezorGradientButton(
                        label: 'Edit profile',
                        icon: Icons.auto_awesome_rounded,
                        onTap: _openEditProfile,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroInitial() {
    return Container(
      decoration: const BoxDecoration(gradient: YezorColors.softGradient),
      child: Center(
        child: Container(
          width: 128,
          height: 128,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: YezorColors.primaryGradient,
          ),
          alignment: Alignment.center,
          child: Text(
            _displayName.isEmpty ? 'Z' : _displayName[0].toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 58,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }

  Widget _completionCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
      child: YezorCard(
        onTap: _openEditProfile,
        child: Row(
          children: [
            SizedBox(
              width: 76,
              height: 76,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 76,
                    height: 76,
                    child: CircularProgressIndicator(
                      value: _profileCompletion,
                      strokeWidth: 6,
                      color: YezorColors.primary,
                      backgroundColor: YezorColors.border,
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  Text(
                    '${(_profileCompletion * 100).round()}%',
                    maxLines: 1,
                    style: const TextStyle(
                      color: YezorColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Make your profile stand out',
                    style: YezorText.cardTitle,
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Complete your profile to improve your match quality.',
                    style: YezorText.muted,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              color: YezorColors.primary,
              size: 17,
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoGrid() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Your photos', style: YezorText.sectionTitle),
              ),
              TextButton(
                onPressed: _openEditProfile,
                child: const Text(
                  'Manage',
                  style: TextStyle(
                    color: YezorColors.primary,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 6,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.78,
            ),
            itemBuilder: (context, index) {
              if (index >= _photos.length) {
                return GestureDetector(
                  onTap: _openEditProfile,
                  child: Container(
                    decoration: BoxDecoration(
                      color: YezorColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(YezorRadius.lg),
                      border: Border.all(color: YezorColors.borderStrong),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          color: YezorColors.primary,
                          size: 30,
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Add photo',
                          style: TextStyle(
                            color: YezorColors.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final photo = _photos[index];

              return GestureDetector(
                onTap: _openEditProfile,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(YezorRadius.lg),
                      child: Image.network(photo, fit: BoxFit.cover),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(YezorRadius.lg),
                        border: Border.all(
                          color: index == 0
                              ? YezorColors.primary
                              : YezorColors.border,
                          width: index == 0 ? 2 : 1,
                        ),
                      ),
                    ),
                    if (index == 0)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            gradient: YezorColors.primaryGradient,
                            borderRadius: BorderRadius.circular(
                              YezorRadius.pill,
                            ),
                          ),
                          child: const Text(
                            'MAIN',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _infoCard(String title, IconData icon, Widget child) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
      child: YezorCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: YezorColors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: YezorColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: YezorText.sectionTitle)),
              ],
            ),
            const SizedBox(height: 18),
            child,
          ],
        ),
      ),
    );
  }

  Widget _chipWrap(List<String> items) {
    final clean = items.where((item) => item != 'Not added').toList();

    if (clean.isEmpty) {
      return const Text('Nothing added yet.', style: YezorText.muted);
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: clean
          .map((item) => YezorChip(label: item, active: true))
          .toList(),
    );
  }

  Widget _modernAbout() {
    return _infoCard(
      'About me',
      Icons.auto_awesome_outlined,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _firstText([
              _profile?['bio'],
              _profile?['about'],
              'Tell people a little more about yourself.',
            ]),
            style: YezorText.body,
          ),
          const SizedBox(height: 22),
          const Text("I'm into", style: YezorText.cardTitle),
          const SizedBox(height: 10),
          _chipWrap(
            _displayArray(_profile?['interests'] ?? _profile?['sexuality']),
          ),
          const SizedBox(height: 22),
          const Text("I'm looking for", style: YezorText.cardTitle),
          const SizedBox(height: 10),
          _chipWrap(_displayArray(_profile?['lookingFor'])),
        ],
      ),
    );
  }

  Widget _modernRoles() {
    return _infoCard(
      'My dynamic',
      Icons.bolt_rounded,
      _chipWrap(
        _displayArray(
          _profile?['roles'] ?? _profile?['bdsmRoles'] ?? _profile?['desires'],
        ),
      ),
    );
  }

  Widget _modernInsights() {
    return _infoCard(
      'Insights',
      Icons.analytics_outlined,
      Column(
        children: [
          _ModernDetail(label: 'Profile views', value: '$_profileViews'),
          _ModernDetail(
            label: 'Messages received',
            value: '$_messagesReceived',
          ),
          _ModernDetail(label: 'Messages sent', value: '$_messagesSent'),
          _ModernDetail(
            label: 'Wall posts',
            value: '${_wallPosts.length}',
            last: true,
          ),
        ],
      ),
    );
  }

  Widget _modernDetails() {
    final personalDetails = _asMap(_profile?['personalDetails']);

    final details = [
      MapEntry(
        'Gender',
        _firstText([
          _profile?['gender'],
          personalDetails['gender'],
          'Not added',
        ]),
      ),
      MapEntry(
        'Relationship',
        _firstText([
          _profile?['relationshipStatus'],
          personalDetails['relationshipStatus'],
          'Not added',
        ]),
      ),
      MapEntry(
        'Orientation',
        _firstText([
          _profile?['orientation'],
          personalDetails['orientation'],
          'Not added',
        ]),
      ),
      MapEntry(
        'Languages',
        _firstText([
          _displayArray(
            _profile?['languages'] ?? personalDetails['languages'],
          ).join(', '),
          'Not added',
        ]),
      ),
      MapEntry(
        'Zodiac',
        _firstText([
          _profile?['zodiac'],
          personalDetails['zodiac'],
          'Not added',
        ]),
      ),
      MapEntry(
        'Education',
        _firstText([
          _profile?['education'],
          personalDetails['education'],
          'Not added',
        ]),
      ),
    ];

    return _infoCard(
      'Details',
      Icons.person_outline_rounded,
      Column(
        children: details.asMap().entries.map((entry) {
          return _ModernDetail(
            label: entry.value.key,
            value: entry.value.value,
            last: entry.key == details.length - 1,
          );
        }).toList(),
      ),
    );
  }

  Widget _profileActions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 36),
      child: Column(
        children: [
          YezorGradientButton(
            label: 'Edit profile',
            icon: Icons.edit_rounded,
            onTap: _openEditProfile,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: OutlinedButton.icon(
              onPressed: _loggingOut ? null : _logout,
              icon: const Icon(Icons.logout_rounded, color: danger),
              label: Text(
                _loggingOut ? 'Logging out...' : 'Logout',
                style: const TextStyle(
                  color: danger,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: YezorColors.background,
        body: Center(
          child: CircularProgressIndicator(color: YezorColors.primary),
        ),
      );
    }

    if (_profile == null) {
      return Scaffold(
        backgroundColor: YezorColors.background,
        body: SafeArea(
          child: YezorEmptyState(
            icon: Icons.person_off_outlined,
            title: 'Profile unavailable',
            message: 'We could not load your profile right now.',
            buttonText: 'Try again',
            onTap: _loadProfile,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: YezorColors.background,
      body: RefreshIndicator(
        color: YezorColors.primary,
        onRefresh: _loadProfile,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverSafeArea(
              bottom: false,
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _modernHero(),
                  _completionCard(),
                  _photoGrid(),
                  _modernRoles(),
                  _modernAbout(),
                  _modernDetails(),
                  _modernInsights(),
                  _profileActions(),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _setController(String key, String value) {
    _controllers[key]?.text = value;
  }

  String _value(String key) {
    return _controllers[key]?.text.trim() ?? '';
  }

  String _text(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  String _toText(dynamic value) {
    if (value == null) return '';

    if (value is Iterable) {
      return value.map((item) => item.toString()).join(', ');
    }

    return value.toString();
  }

  List<String> _toArray(String value) {
    return value
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  List<String> _displayArray(dynamic value) {
    if (value is Iterable) {
      final items = value
          .map((item) => item.toString())
          .where((item) => item.isNotEmpty)
          .toList();

      return items.isEmpty ? <String>['Not added'] : items;
    }

    final text = _text(value);

    return text.isEmpty ? <String>['Not added'] : <String>[text];
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }

  String _firstText(List<dynamic> values) {
    for (final value in values) {
      final text = _text(value).trim();

      if (text.isNotEmpty) {
        return text;
      }
    }

    return '';
  }

  int _timestampMilliseconds(dynamic value) {
    if (value is Timestamp) {
      return value.millisecondsSinceEpoch;
    }

    return 0;
  }

  String _labelFromKey(String key) {
    final buffer = StringBuffer();

    for (var index = 0; index < key.length; index++) {
      final character = key[index];

      if (index > 0 && character == character.toUpperCase()) {
        buffer.write(' ');
      }

      buffer.write(character);
    }

    final text = buffer.toString();

    return text.isEmpty ? '' : '${text[0].toUpperCase()}${text.substring(1)}';
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: YezorColors.surface, content: Text(message)),
    );
  }
}

class _ModernDetail extends StatelessWidget {
  const _ModernDetail({
    required this.label,
    required this.value,
    this.last = false,
  });

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: YezorText.label)),
            const SizedBox(width: 16),
            Flexible(
              child: Text(
                value.isEmpty ? 'Not added' : value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: YezorColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        if (!last) ...[
          const SizedBox(height: 14),
          const Divider(height: 1, color: YezorColors.border),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}
