import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/zenya_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const Color background = ZenyaColors.background;
  static const Color surface = ZenyaColors.surface;
  static const Color card = ZenyaColors.card;
  static const Color border = ZenyaColors.border;
  static const Color primary = ZenyaColors.primary;
  static const Color secondary = ZenyaColors.secondary;
  static const Color muted = ZenyaColors.textMuted;
  static const Color danger = ZenyaColors.danger;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  bool _loading = true;
  bool _saving = false;
  bool _loggingOut = false;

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
    if (_uid.isEmpty) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }

    try {
      if (mounted) {
        setState(() => _loading = true);
      }

      final userSnapshot = await _db.collection('users').doc(_uid).get();

      if (!userSnapshot.exists) {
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
    try {
      var sent = 0;
      var received = 0;

      QuerySnapshot<Map<String, dynamic>> chatsSnapshot;

      try {
        chatsSnapshot = await _db
            .collection('chats')
            .where('users', arrayContains: _uid)
            .get();
      } catch (_) {
        chatsSnapshot = await _db
            .collection('chats')
            .where('participants', arrayContains: _uid)
            .get();
      }

      for (final chat in chatsSnapshot.docs) {
        final messages = await chat.reference.collection('messages').get();

        for (final messageDocument in messages.docs) {
          final message = messageDocument.data();

          if (_text(message['senderId']) == _uid) {
            sent++;
          }

          if (_text(message['receiverId']) == _uid) {
            received++;
          }
        }
      }

      if (mounted) {
        setState(() {
          _messagesSent = sent;
          _messagesReceived = received;
        });
      }
    } catch (_) {}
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
                    border: Border.fromBorderSide(BorderSide(color: border)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 46,
                        height: 5,
                        margin: const EdgeInsets.only(top: 12),
                        decoration: BoxDecoration(
                          color: border,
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
                                          color: Colors.white,
                                          fontSize: 25,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      SizedBox(height: 5),
                                      Text(
                                        'Keep your profile updated for better matches.',
                                        style: TextStyle(
                                          color: muted,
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
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            for (final field in editableFields)
                              _buildEditField(field, setModalState),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 56,
                              child: FilledButton(
                                onPressed: _saving ? null : _saveProfile,
                                style: FilledButton.styleFrom(
                                  backgroundColor: secondary,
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
              color: Colors.white,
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
              style: const TextStyle(color: Colors.white),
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
                  color: card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _value(key).isEmpty
                            ? 'Select ${_labelFromKey(key)}'
                            : _value(key),
                        style: TextStyle(
                          color: _value(key).isEmpty ? muted : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: secondary,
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
      backgroundColor: surface,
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
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(selectionContext).pop(),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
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
                                              : Colors.white,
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
                              backgroundColor: secondary,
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
      hintStyle: const TextStyle(color: muted),
      filled: true,
      fillColor: card,
      contentPadding: const EdgeInsets.all(14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: primary),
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: background,
        body: Center(child: CircularProgressIndicator(color: secondary)),
      );
    }

    if (_profile == null) {
      return Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Center(
            child: TextButton(
              onPressed: _loadProfile,
              child: const Text(
                'Profile not found. Tap to retry.',
                style: TextStyle(color: primary),
              ),
            ),
          ),
        ),
      );
    }

    final personalDetails = _asMap(_profile?['personalDetails']);

    return Scaffold(
      backgroundColor: background,
      body: RefreshIndicator(
        color: primary,
        onRefresh: _loadProfile,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _buildHero()),
            SliverToBoxAdapter(
              child: _ProfileSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionHeader(
                      title: 'Photos',
                      action: 'Edit',
                      onTap: _openEditProfile,
                    ),
                    if (_photos.isEmpty)
                      const Text(
                        'No photos uploaded yet.',
                        style: TextStyle(color: muted),
                      )
                    else
                      SizedBox(
                        height: 100,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _photos.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 9),
                          itemBuilder: (context, index) {
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.network(
                                _photos[index],
                                width: 94,
                                height: 94,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) {
                                  return Container(
                                    width: 94,
                                    height: 94,
                                    color: surface,
                                    child: const Icon(
                                      Icons.broken_image_rounded,
                                      color: muted,
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _ProfileSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTitle('BDSM Roles'),
                    const _SubTitle('I am'),
                    _ChipWrap(
                      items: _displayArray(
                        _profile?['roles'] ??
                            _profile?['bdsmRoles'] ??
                            _profile?['desires'],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _ProfileSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTitle('About me'),
                    const _SubTitle("I'm into"),
                    _ChipWrap(
                      items: _displayArray(
                        _profile?['interests'] ?? _profile?['sexuality'],
                      ),
                    ),
                    const _SubTitle("I'm looking for"),
                    _ChipWrap(items: _displayArray(_profile?['lookingFor'])),
                    const _InfoHeading('Description'),
                    Text(
                      _firstText([
                        _profile?['bio'],
                        _profile?['about'],
                        'No description added yet.',
                      ]),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        height: 1.45,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const _InfoHeading('Limits'),
                    Text(
                      _firstText([_profile?['limits'], 'Not added']),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        height: 1.45,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _ProfileSection(
                child: Column(
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: _SectionTitle('Insights'),
                    ),
                    const _DetailRow(label: 'Last visible login', value: 'Now'),
                    _DetailRow(label: 'Profile views', value: '$_profileViews'),
                    _DetailRow(
                      label: 'Messages received',
                      value: '$_messagesReceived',
                    ),
                    _DetailRow(label: 'Messages sent', value: '$_messagesSent'),
                    _DetailRow(
                      label: 'Response rate',
                      value: _messagesReceived > 0 ? 'Active' : 'No data',
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _ProfileSection(
                child: Column(
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: _SectionTitle('Personal details'),
                    ),
                    _DetailRow(
                      label: 'Gender',
                      value: _firstText([
                        _profile?['gender'],
                        personalDetails['gender'],
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Relationship status',
                      value: _firstText([
                        _profile?['relationshipStatus'],
                        _profile?['relationshipType'],
                        personalDetails['relationshipStatus'],
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Height',
                      value: _firstText([
                        _profile?['height'],
                        personalDetails['height'],
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Weight',
                      value: _firstText([
                        _profile?['weight'],
                        personalDetails['weight'],
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Beard',
                      value: _firstText([
                        _profile?['beard'],
                        personalDetails['beard'],
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Orientation',
                      value: _firstText([
                        _profile?['orientation'],
                        personalDetails['orientation'],
                        _toText(_profile?['sexuality']),
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Languages',
                      value: _firstText([
                        _toText(
                          _profile?['languages'] ??
                              personalDetails['languages'],
                        ),
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Zodiac sign',
                      value: _firstText([
                        _profile?['zodiac'],
                        personalDetails['zodiac'],
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Education',
                      value: _firstText([
                        _profile?['education'],
                        personalDetails['education'],
                        'Not added',
                      ]),
                    ),
                    _DetailRow(
                      label: 'Religion',
                      value: _firstText([
                        _profile?['religion'],
                        personalDetails['religion'],
                        'Not added',
                      ]),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _ProfileSection(
                child: Column(
                  children: [
                    _sectionHeader(
                      title: 'Visitors',
                      action: 'All',
                      onTap: _openVisitors,
                    ),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        onPressed: _openVisitors,
                        style: FilledButton.styleFrom(
                          backgroundColor: secondary,
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: const Text(
                          'View profile visitors',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _ProfileSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTitle('Wall'),
                    if (_wallPosts.isEmpty)
                      const Text(
                        'No wall posts yet.',
                        style: TextStyle(color: muted),
                      )
                    else
                      for (final post in _wallPosts)
                        _WallPost(
                          post: post,
                          displayName: _displayName,
                          mainPhoto: _mainPhoto,
                          gender: _firstText([_profile?['gender'], 'User']),
                          age: _firstText([_profile?['age'], '?']),
                        ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
                child: SizedBox(
                  height: 56,
                  child: FilledButton(
                    onPressed: _openEditProfile,
                    style: FilledButton.styleFrom(
                      backgroundColor: secondary,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'Edit Profile',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 130),
                child: SizedBox(
                  height: 56,
                  child: OutlinedButton(
                    onPressed: _loggingOut ? null : _logout,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: danger,
                      side: const BorderSide(color: danger),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: Text(
                      _loggingOut ? 'Logging out...' : 'Logout',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHero() {
    return SizedBox(
      height: 520,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_mainPhoto.isNotEmpty)
            Image.network(
              _mainPhoto,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _heroPlaceholder(),
            )
          else
            _heroPlaceholder(),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.20),
                  ZenyaColors.background.withValues(alpha: 0.80),
                ],
                stops: [0.45, 0.65, 1],
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 25, 24, 28),
              decoration: const BoxDecoration(
                color: background,
                borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
                border: Border(top: BorderSide(color: border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          _displayName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: secondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (_verified) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 20,
                          height: 20,
                          decoration: const BoxDecoration(
                            color: secondary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _metaText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _openEditProfile,
                    style: FilledButton.styleFrom(
                      backgroundColor: secondary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 13,
                      ),
                    ),
                    child: const Text(
                      'Edit profile',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroPlaceholder() {
    return Container(
      color: card,
      alignment: Alignment.center,
      child: Text(
        _displayName.isEmpty ? '?' : _displayName[0].toUpperCase(),
        style: const TextStyle(
          color: secondary,
          fontSize: 82,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _sectionHeader({
    required String title,
    required String action,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          TextButton(
            onPressed: onTap,
            child: Text(
              action,
              style: const TextStyle(
                color: primary,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openVisitors() {
    Navigator.of(context).pushNamed('/visitors');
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

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(backgroundColor: surface, content: Text(message)));
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      decoration: const BoxDecoration(
        color: _ProfileScreenState.card,
        border: Border(
          top: BorderSide(color: _ProfileScreenState.background, width: 7),
        ),
      ),
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 24,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _SubTitle extends StatelessWidget {
  const _SubTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 14),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _InfoHeading extends StatelessWidget {
  const _InfoHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 5),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _ChipWrap extends StatelessWidget {
  const _ChipWrap({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: items.map((item) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: _ProfileScreenState.background,
            borderRadius: BorderRadius.circular(50),
            border: Border.all(color: _ProfileScreenState.border),
          ),
          child: Text(
            item,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _ProfileScreenState.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value.isEmpty ? 'Not added' : value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WallPost extends StatelessWidget {
  const _WallPost({
    required this.post,
    required this.displayName,
    required this.mainPhoto,
    required this.gender,
    required this.age,
  });

  final Map<String, dynamic> post;
  final String displayName;
  final String mainPhoto;
  final String gender;
  final String age;

  @override
  Widget build(BuildContext context) {
    final caption = post['caption']?.toString() ?? '';
    final imageUrl = post['imageUrl']?.toString() ?? '';

    var likes = 0;

    final rawLikes = post['likeCount'] ?? post['likes'];

    if (rawLikes is num) {
      likes = rawLikes.toInt();
    } else if (rawLikes is Iterable) {
      likes = rawLikes.length;
    }

    String date = 'Recently';

    final createdAt = post['createdAt'];

    if (createdAt is Timestamp) {
      final value = createdAt.toDate();

      date = '${value.day}/${value.month}/${value.year}';
    }

    return Container(
      padding: const EdgeInsets.only(bottom: 20),
      margin: const EdgeInsets.only(bottom: 24),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _ProfileScreenState.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: mainPhoto.isEmpty
                    ? Container(
                        width: 46,
                        height: 46,
                        color: _ProfileScreenState.background,
                        alignment: Alignment.center,
                        child: Text(
                          displayName.isEmpty
                              ? '?'
                              : displayName[0].toUpperCase(),
                          style: const TextStyle(
                            color: _ProfileScreenState.secondary,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      )
                    : Image.network(
                        mainPhoto,
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      '$date • $gender • ${age}y.o.',
                      style: const TextStyle(
                        color: _ProfileScreenState.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                '•••',
                style: TextStyle(
                  color: _ProfileScreenState.muted,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 15),
            Text(
              caption,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                height: 1.4,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (imageUrl.isNotEmpty) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.network(
                imageUrl,
                width: double.infinity,
                height: 320,
                fit: BoxFit.cover,
              ),
            ),
          ],
          const SizedBox(height: 13),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Comment',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                '$likes♡',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
