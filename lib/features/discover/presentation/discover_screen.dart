import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/zenya_theme.dart';

import '../../chats/presentation/chat_room_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  static const Color background = ZenyaColors.background;
  static const Color surface = ZenyaColors.surface;
  static const Color border = ZenyaColors.border;
  static const Color primary = ZenyaColors.primary;
  static const Color muted = ZenyaColors.textMuted;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final TextEditingController _cityController = TextEditingController();

  List<Map<String, dynamic>> _allProfiles = [];
  List<Map<String, dynamic>> _profiles = [];

  int _index = 0;
  int _photoIndex = 0;

  bool _loading = true;
  bool _liking = false;
  bool _filterVisible = false;

  String _selectedGender = 'Any';
  String _selectedAge = 'Any';
  String _selectedCountry = 'Any';
  String _selectedDesire = 'Any';

  static const List<Map<String, String>> _tabs = [
    {'key': 'discover', 'label': 'SPANKS', 'icon': '▰'},
    {'key': 'kinksters', 'label': 'KINKSTERS', 'icon': '♞'},
    {'key': 'ads', 'label': 'KINKY ADS', 'icon': '▸'},
    {'key': 'locations', 'label': 'LOCATIONS', 'icon': '●'},
    {'key': 'events', 'label': 'EVENTS', 'icon': '▣'},
  ];

  static const List<String> _genderFilters = [
    'Any',
    'Male',
    'Female',
    'Non-Binary',
    'Trans Male',
    'Trans Female',
    'Couple',
  ];

  static const List<String> _ageFilters = [
    'Any',
    '18-25',
    '26-35',
    '36-45',
    '46+',
  ];

  static const List<String> _countryFilters = [
    'Any',
    'Australia',
    'Sri Lanka',
    'United States',
    'United Kingdom',
    'Canada',
    'India',
  ];

  static const List<String> _desireFilters = [
    'Any',
    'Dating',
    'Relationship',
    'Friends',
    'Casual',
    'Kinky Dates',
    'BDSM Lovers',
  ];

  String get _uid => _auth.currentUser?.uid ?? '';

  Map<String, dynamic>? get _profile {
    if (_index < 0 || _index >= _profiles.length) return null;
    return _profiles[_index];
  }

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  @override
  void dispose() {
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _loadProfiles() async {
    if (_uid.isEmpty) {
      setState(() => _loading = false);
      return;
    }

    try {
      setState(() => _loading = true);

      final blockedIds = await _loadBlockedUsers();
      final matchedIds = await _loadMatchedUsers();

      final snapshot = await _db.collection('users').get();

      final loaded = snapshot.docs
          .map((doc) {
            final data = doc.data();
            return <String, dynamic>{'id': doc.id, ...data};
          })
          .where((user) {
            final userId = _userId(user);

            if (userId.isEmpty) return false;
            if (userId == _uid) return false;
            if (blockedIds.contains(userId)) return false;
            if (matchedIds.contains(userId)) return false;
            if (user['isHidden'] == true) return false;

            return true;
          })
          .toList();

      setState(() {
        _allProfiles = loaded;
        _profiles = _applyFiltersToList(loaded);
        _index = 0;
        _photoIndex = 0;
        _loading = false;
      });

      await _recordProfileView();
    } catch (error) {
      setState(() => _loading = false);
      _showMessage('Could not load profiles.');
    }
  }

  Future<List<String>> _loadBlockedUsers() async {
    final blocked = <String>{};

    final blockedByMe = await _db
        .collection('blocks')
        .where('blockerId', isEqualTo: _uid)
        .get();

    final blockedMe = await _db
        .collection('blocks')
        .where('blockedUserId', isEqualTo: _uid)
        .get();

    for (final doc in blockedByMe.docs) {
      final id = doc.data()['blockedUserId'];
      if (id is String) blocked.add(id);
    }

    for (final doc in blockedMe.docs) {
      final id = doc.data()['blockerId'];
      if (id is String) blocked.add(id);
    }

    return blocked.toList();
  }

  Future<List<String>> _loadMatchedUsers() async {
    final matched = <String>{};

    final snapshot = await _db
        .collection('matches')
        .where('users', arrayContains: _uid)
        .get();

    for (final doc in snapshot.docs) {
      final data = doc.data();

      if (data['status'] != null && data['status'] != 'active') continue;

      final users = data['users'];

      if (users is List) {
        for (final userId in users) {
          if (userId is String && userId != _uid) {
            matched.add(userId);
          }
        }
      }
    }

    return matched.toList();
  }

  List<Map<String, dynamic>> _applyFiltersToList(
    List<Map<String, dynamic>> list,
  ) {
    return list.where((user) {
      if (_selectedGender != 'Any') {
        if (_text(user['gender']).toLowerCase() !=
            _selectedGender.toLowerCase()) {
          return false;
        }
      }

      if (_selectedCountry != 'Any') {
        if (_text(user['country']).toLowerCase() !=
            _selectedCountry.toLowerCase()) {
          return false;
        }
      }

      final city = _cityController.text.trim();

      if (city.isNotEmpty) {
        if (!_text(user['city']).toLowerCase().contains(city.toLowerCase())) {
          return false;
        }
      }

      if (_selectedAge != 'Any') {
        final age = _toInt(user['age']);

        if (age == 0) return false;
        if (_selectedAge == '18-25' && (age < 18 || age > 25)) return false;
        if (_selectedAge == '26-35' && (age < 26 || age > 35)) return false;
        if (_selectedAge == '36-45' && (age < 36 || age > 45)) return false;
        if (_selectedAge == '46+' && age < 46) return false;
      }

      if (_selectedDesire != 'Any') {
        final desires = [
          ..._asArray(user['desires']),
          ..._asArray(user['lookingFor']),
        ].map((item) => item.toLowerCase()).toList();

        if (!desires.contains(_selectedDesire.toLowerCase())) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  void _applyFilters() {
    setState(() {
      _profiles = _applyFiltersToList(_allProfiles);
      _index = 0;
      _photoIndex = 0;
      _filterVisible = false;
    });

    _recordProfileView();
  }

  void _resetFilters() {
    setState(() {
      _selectedGender = 'Any';
      _selectedAge = 'Any';
      _selectedCountry = 'Any';
      _selectedDesire = 'Any';
      _cityController.clear();
      _profiles = _allProfiles;
      _index = 0;
      _photoIndex = 0;
      _filterVisible = false;
    });

    _recordProfileView();
  }

  Future<void> _recordProfileView() async {
    final profile = _profile;
    if (profile == null) return;

    final viewedUserId = _userId(profile);
    if (viewedUserId.isEmpty || viewedUserId == _uid) return;

    await _db.collection('profileViews').add({
      'viewerId': _uid,
      'profileUserId': viewedUserId,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<Map<String, dynamic>> _likeUser(String likedUserId) async {
    final likeId = '${_uid}_$likedUserId';

    await _db.collection('likes').doc(likeId).set({
      'fromUserId': _uid,
      'toUserId': likedUserId,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final reverseLike = await _db
        .collection('likes')
        .doc('${likedUserId}_$_uid')
        .get();

    if (!reverseLike.exists) {
      return {'matched': false};
    }

    final chatId = _stablePairId(_uid, likedUserId);

    await _db.collection('matches').doc(chatId).set({
      'matchId': chatId,
      'chatId': chatId,
      'users': [_uid, likedUserId],
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
      'lastMessageAt': null,
    }, SetOptions(merge: true));

    await _db.collection('chats').doc(chatId).set({
      'chatId': chatId,
      'users': [_uid, likedUserId],
      'createdAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
      'lastMessageAt': null,
      'typing': {_uid: false, likedUserId: false},
      'unreadCounts': {_uid: 0, likedUserId: 0},
    }, SetOptions(merge: true));

    return {'matched': true, 'chatId': chatId};
  }

  Future<void> _handleLike() async {
    final profile = _profile;
    if (profile == null || _liking) return;

    final likedUserId = _userId(profile);
    if (likedUserId.isEmpty) return;

    try {
      setState(() => _liking = true);

      final result = await _likeUser(likedUserId);

      if (result['matched'] == true && mounted) {
        final goChat = await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              backgroundColor: surface,
              title: const Text(
                "It's a match! 🎉",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              content: const Text(
                'You can now start chatting.',
                style: TextStyle(color: muted),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Later', style: TextStyle(color: muted)),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: FilledButton.styleFrom(backgroundColor: primary),
                  child: const Text('Message'),
                ),
              ],
            );
          },
        );

        setState(() {
          _profiles.removeWhere((item) => _userId(item) == likedUserId);
          if (_index >= _profiles.length) _index = _profiles.length - 1;
          if (_index < 0) _index = 0;
          _photoIndex = 0;
        });

        if (goChat == true && mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatRoomScreen(
                chatId: result['chatId'].toString(),
                otherUserId: likedUserId,
                name: _name(profile),
              ),
            ),
          );
        }
      } else {
        _nextProfile();
      }
    } catch (error) {
      _showMessage('Like failed.');
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  void _nextProfile() {
    setState(() {
      _photoIndex = 0;
      _index++;
    });

    _recordProfileView();
  }

  void _nextPhoto() {
    final photos = _profilePhotos(_profile);
    if (photos.length <= 1) return;

    setState(() {
      _photoIndex = (_photoIndex + 1) % photos.length;
    });
  }

  void _previousPhoto() {
    final photos = _profilePhotos(_profile);
    if (photos.length <= 1) return;

    setState(() {
      _photoIndex = _photoIndex == 0 ? photos.length - 1 : _photoIndex - 1;
    });
  }

  String _stablePairId(String a, String b) {
    final ids = [a, b]..sort();
    return ids.join('_');
  }

  String _userId(Map<String, dynamic> user) {
    return _firstText([user['uid'], user['id']]);
  }

  String _name(Map<String, dynamic> user) {
    return _firstText([user['displayName'], user['firstName'], 'Unknown']);
  }

  String _text(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  String _firstText(List<dynamic> values) {
    for (final value in values) {
      final text = _text(value).trim();
      if (text.isNotEmpty) return text;
    }

    return '';
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  List<String> _asArray(dynamic value) {
    if (value is Iterable) {
      return value.map((item) => item.toString()).toList();
    }

    final text = _text(value);
    return text.isEmpty ? [] : [text];
  }

  String _asFirstText(dynamic value) {
    if (value is Iterable) {
      return value.isEmpty ? 'Not added' : value.first.toString();
    }

    final text = _text(value);
    return text.isEmpty ? 'Not added' : text;
  }

  bool _isVerified(Map<String, dynamic>? user) {
    if (user == null) return false;

    return user['verified'] == true ||
        user['idVerificationCompleted'] == true ||
        _text(user['verificationStatus']).toLowerCase() == 'approved';
  }

  List<String> _profilePhotos(Map<String, dynamic>? user) {
    if (user == null) return [];

    final photos = <String>[];

    void add(dynamic value) {
      final url = _text(value).trim();
      if (url.isNotEmpty && !photos.contains(url)) photos.add(url);
    }

    add(user['mainPhotoUrl']);
    add(user['photoUrl']);

    final rawPhotos = user['photos'];

    if (rawPhotos is Iterable) {
      for (final photo in rawPhotos) {
        if (photo is String) {
          add(photo);
        } else if (photo is Map) {
          add(photo['photoUrl'] ?? photo['url'] ?? photo['uri']);
        }
      }
    }

    return photos;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(backgroundColor: surface, content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final photos = _profilePhotos(profile);
    final currentPhoto = photos.isNotEmpty && _photoIndex < photos.length
        ? photos[_photoIndex]
        : '';

    if (_loading) {
      return const Scaffold(
        backgroundColor: background,
        body: Center(child: CircularProgressIndicator(color: primary)),
      );
    }

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(
              onFilter: () {
                setState(() => _filterVisible = true);
              },
            ),
            const _CategoryTabs(),
            Expanded(
              child: profile == null
                  ? _EmptyDiscover(
                      onReset: _resetFilters,
                      onReload: _loadProfiles,
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(28, 0, 28, 106),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (currentPhoto.isNotEmpty)
                              Image.network(
                                currentPhoto,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    _PlaceholderPhoto(name: _name(profile)),
                              )
                            else
                              _PlaceholderPhoto(name: _name(profile)),
                            Positioned(
                              top: 0,
                              left: 0,
                              bottom: 150,
                              width: MediaQuery.sizeOf(context).width / 2,
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onTap: _previousPhoto,
                              ),
                            ),
                            Positioned(
                              top: 0,
                              right: 0,
                              bottom: 150,
                              width: MediaQuery.sizeOf(context).width / 2,
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onTap: _nextPhoto,
                              ),
                            ),
                            Positioned(
                              top: 14,
                              left: 14,
                              right: 14,
                              child: Row(
                                children: List.generate(
                                  photos.isEmpty ? 1 : photos.length,
                                  (i) => Expanded(
                                    child: Container(
                                      height: 3,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: i == _photoIndex
                                            ? Colors.white
                                            : Colors.white.withValues(
                                                alpha: 0.35,
                                              ),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.transparent,
                                      ZenyaColors.overlayDark,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 20,
                              right: 20,
                              bottom: 150,
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          '${_name(profile)}${profile['age'] != null ? ', ${profile['age']}y.o.' : ''}',
                                          textAlign: TextAlign.center,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 26,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                      if (_isVerified(profile)) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          width: 21,
                                          height: 21,
                                          decoration: const BoxDecoration(
                                            color: primary,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.check_rounded,
                                            color: Colors.black,
                                            size: 15,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${_firstText([profile['gender'], 'User'])} · ${_asFirstText(profile['sexuality'])} · <1 km',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (_firstText([
                                    profile['bio'],
                                    profile['about'],
                                  ]).isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      _firstText([
                                        profile['bio'],
                                        profile['about'],
                                      ]),
                                      maxLines: 2,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 28,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _RoundActionButton(
                                    label: '×',
                                    fontSize: 58,
                                    onTap: _nextProfile,
                                  ),
                                  const SizedBox(width: 26),
                                  _RoundActionButton(
                                    label: '♥',
                                    fontSize: 42,
                                    loading: _liking,
                                    onTap: _handleLike,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
      bottomSheet: _filterVisible
          ? _FilterSheet(
              selectedGender: _selectedGender,
              selectedAge: _selectedAge,
              selectedCountry: _selectedCountry,
              selectedDesire: _selectedDesire,
              cityController: _cityController,
              onGender: (v) => setState(() => _selectedGender = v),
              onAge: (v) => setState(() => _selectedAge = v),
              onCountry: (v) => setState(() => _selectedCountry = v),
              onDesire: (v) => setState(() => _selectedDesire = v),
              onClose: () => setState(() => _filterVisible = false),
              onReset: _resetFilters,
              onApply: _applyFilters,
            )
          : null,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onFilter});

  final VoidCallback onFilter;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 20),
      child: Row(
        children: [
          const SizedBox(width: 36),
          const Expanded(
            child: Text(
              'Zenya',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          GestureDetector(
            onTap: onFilter,
            child: const SizedBox(
              width: 36,
              height: 36,
              child: Center(
                child: RotatedBox(
                  quarterTurns: 1,
                  child: Text(
                    '≡',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 106,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        scrollDirection: Axis.horizontal,
        itemCount: _DiscoverScreenState._tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 28),
        itemBuilder: (context, index) {
          final item = _DiscoverScreenState._tabs[index];
          final active = index == 0;

          return SizedBox(
            width: 76,
            child: Column(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: active
                        ? _DiscoverScreenState.primary
                        : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _DiscoverScreenState.primary,
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    item['icon']!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  item['label']!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RoundActionButton extends StatelessWidget {
  const _RoundActionButton({
    required this.label,
    required this.fontSize,
    required this.onTap,
    this.loading = false,
  });

  final String label;
  final double fontSize;
  final VoidCallback onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          color: ZenyaColors.primary.withValues(alpha: 0.28),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: loading
            ? const CircularProgressIndicator(color: Colors.white)
            : Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w300,
                  height: 0.9,
                ),
              ),
      ),
    );
  }
}

class _PlaceholderPhoto extends StatelessWidget {
  const _PlaceholderPhoto({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _DiscoverScreenState.surface,
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? 'Z' : name[0].toUpperCase(),
        style: const TextStyle(
          color: _DiscoverScreenState.primary,
          fontSize: 90,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _EmptyDiscover extends StatelessWidget {
  const _EmptyDiscover({required this.onReset, required this.onReload});

  final VoidCallback onReset;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(30, 0, 30, 120),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'No more profiles',
            style: TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Try changing your filters or reload.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _DiscoverScreenState.muted),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onReset,
            style: FilledButton.styleFrom(
              backgroundColor: _DiscoverScreenState.primary,
              foregroundColor: Colors.black,
            ),
            child: const Text('Reset Filters'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onReload, child: const Text('Reload')),
        ],
      ),
    );
  }
}

class _FilterSheet extends StatelessWidget {
  const _FilterSheet({
    required this.selectedGender,
    required this.selectedAge,
    required this.selectedCountry,
    required this.selectedDesire,
    required this.cityController,
    required this.onGender,
    required this.onAge,
    required this.onCountry,
    required this.onDesire,
    required this.onClose,
    required this.onReset,
    required this.onApply,
  });

  final String selectedGender;
  final String selectedAge;
  final String selectedCountry;
  final String selectedDesire;
  final TextEditingController cityController;
  final ValueChanged<String> onGender;
  final ValueChanged<String> onAge;
  final ValueChanged<String> onCountry;
  final ValueChanged<String> onDesire;
  final VoidCallback onClose;
  final VoidCallback onReset;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      padding: const EdgeInsets.all(22),
      decoration: const BoxDecoration(
        color: _DiscoverScreenState.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
        border: Border(top: BorderSide(color: _DiscoverScreenState.border)),
      ),
      child: SafeArea(
        child: ListView(
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Filters',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
            _FilterSection(
              title: 'Gender',
              options: _DiscoverScreenState._genderFilters,
              selected: selectedGender,
              onSelect: onGender,
            ),
            _FilterSection(
              title: 'Age',
              options: _DiscoverScreenState._ageFilters,
              selected: selectedAge,
              onSelect: onAge,
            ),
            _FilterSection(
              title: 'Country',
              options: _DiscoverScreenState._countryFilters,
              selected: selectedCountry,
              onSelect: onCountry,
            ),
            _FilterSection(
              title: 'Looking for',
              options: _DiscoverScreenState._desireFilters,
              selected: selectedDesire,
              onSelect: onDesire,
            ),
            const Text(
              'City',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: cityController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Example: Melbourne',
                hintStyle: const TextStyle(color: _DiscoverScreenState.muted),
                filled: true,
                fillColor: _DiscoverScreenState.surface,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(
                    color: _DiscoverScreenState.border,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(
                    color: _DiscoverScreenState.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onReset,
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: onApply,
                    style: FilledButton.styleFrom(
                      backgroundColor: _DiscoverScreenState.primary,
                      foregroundColor: Colors.black,
                    ),
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterSection extends StatelessWidget {
  const _FilterSection({
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20, top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: options.map((option) {
              final active = selected == option;

              return GestureDetector(
                onTap: () => onSelect(option),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: active
                        ? _DiscoverScreenState.primary.withValues(alpha: 0.18)
                        : _DiscoverScreenState.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active
                          ? _DiscoverScreenState.primary
                          : _DiscoverScreenState.border,
                    ),
                  ),
                  child: Text(
                    option,
                    style: TextStyle(
                      color: active ? Colors.white : _DiscoverScreenState.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
