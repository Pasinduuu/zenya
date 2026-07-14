import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/zenya_theme.dart';
import '../../chats/presentation/chat_room_screen.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../services/discover_service.dart';
import 'sections/spanks_screen.dart';
import 'sections/kinksters_screen.dart';
import 'sections/kinky_ads_screen.dart';
import 'sections/location_filter_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with SingleTickerProviderStateMixin {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final DiscoverService _discoverService = DiscoverService.instance;
  final TextEditingController _cityController = TextEditingController();

  late final AnimationController _cardController;
  late Animation<Offset> _cardAnimation;

  List<Map<String, dynamic>> _allProfiles = [];
  List<Map<String, dynamic>> _profiles = [];
  final List<Map<String, dynamic>> _swipeHistory = [];

  int _index = 0;
  int _photoIndex = 0;

  bool _loading = true;
  bool _liking = false;
  bool _rewinding = false;
  bool _filterVisible = false;

  Offset _dragOffset = Offset.zero;

  String _selectedGender = 'Any';
  String _selectedAge = 'Any';
  String _selectedCountry = 'Any';
  String _selectedDesire = 'Any';

  String get _uid => _auth.currentUser?.uid ?? '';

  Map<String, dynamic>? get _profile {
    if (_index < 0 || _index >= _profiles.length) return null;
    return _profiles[_index];
  }

  Map<String, dynamic>? get _nextProfile {
    final next = _index + 1;
    if (next < 0 || next >= _profiles.length) return null;
    return _profiles[next];
  }

  double get _progress => (_dragOffset.dx.abs() / 160).clamp(0.0, 1.0);
  bool get _isLikeSwipe => _dragOffset.dx >= 0;

  static const List<Map<String, dynamic>> _tabs = [
    {'label': 'SPARKS', 'icon': Icons.auto_awesome_rounded},
    {'label': 'KINKSTERS', 'icon': Icons.local_fire_department_rounded},
    {'label': 'KINKY ADS', 'icon': Icons.campaign_rounded},
    {'label': 'NEARBY', 'icon': Icons.near_me_rounded},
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

  @override
  void initState() {
    super.initState();

    _cardAnimation = const AlwaysStoppedAnimation(Offset.zero);

    _cardController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 340),
        )..addListener(() {
          setState(() {
            _dragOffset = _cardAnimation.value;
          });
        });

    _loadProfiles();
  }

  @override
  void dispose() {
    _cardController.dispose();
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

      await _discoverService.resetDailyLikesIfNeeded();

      final blockedIds = await _loadBlockedUsers();
      final matchedIds = await _loadMatchedUsers();
      final snapshot = await _db.collection('users').get();

      final loaded = snapshot.docs
          .map((doc) {
            return {'id': doc.id, ...doc.data()};
          })
          .where((user) {
            final id = _userId(user);

            if (id.isEmpty) return false;
            if (id == _uid) return false;
            if (blockedIds.contains(id)) return false;
            if (matchedIds.contains(id)) return false;
            if (user['isHidden'] == true) return false;

            return true;
          })
          .toList();

      if (!mounted) return;

      setState(() {
        _allProfiles = loaded;
        _profiles = _applyFiltersToList(loaded);
        _index = 0;
        _photoIndex = 0;
        _swipeHistory.clear();
        _dragOffset = Offset.zero;
        _loading = false;
      });

      await _recordProfileView();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not load profiles.');
    }
  }

  Future<List<String>> _loadBlockedUsers() async {
    final blocked = <String>{};

    final byMe = await _db
        .collection('blocks')
        .where('blockerId', isEqualTo: _uid)
        .get();

    final blockedMe = await _db
        .collection('blocks')
        .where('blockedUserId', isEqualTo: _uid)
        .get();

    for (final doc in byMe.docs) {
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
      final users = data['users'];

      if (data['status'] != null && data['status'] != 'active') continue;

      if (users is List) {
        for (final id in users) {
          if (id is String && id != _uid) matched.add(id);
        }
      }
    }

    return matched.toList();
  }

  List<Map<String, dynamic>> _applyFiltersToList(
    List<Map<String, dynamic>> list,
  ) {
    return list.where((user) {
      if (_selectedGender != 'Any' &&
          _text(user['gender']).toLowerCase() !=
              _selectedGender.toLowerCase()) {
        return false;
      }

      if (_selectedCountry != 'Any' &&
          _text(user['country']).toLowerCase() !=
              _selectedCountry.toLowerCase()) {
        return false;
      }

      final city = _cityController.text.trim();

      if (city.isNotEmpty &&
          !_text(user['city']).toLowerCase().contains(city.toLowerCase())) {
        return false;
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
        final values = [
          ..._asArray(user['desires']),
          ..._asArray(user['lookingFor']),
        ].map((item) => item.toLowerCase()).toList();

        if (!values.contains(_selectedDesire.toLowerCase())) return false;
      }

      return true;
    }).toList();
  }

  void _applyFilters() {
    setState(() {
      _profiles = _applyFiltersToList(_allProfiles);
      _index = 0;
      _photoIndex = 0;
      _dragOffset = Offset.zero;
      _filterVisible = false;
      _swipeHistory.clear();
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
      _dragOffset = Offset.zero;
      _filterVisible = false;
      _swipeHistory.clear();
    });

    _recordProfileView();
  }

  Future<void> _recordProfileView() async {
    final profile = _profile;
    if (profile == null) return;

    final id = _userId(profile);
    if (id.isEmpty || id == _uid) return;

    await _discoverService.trackProfileView(id);
  }

  void _saveHistory(Map<String, dynamic> profile, String action) {
    _swipeHistory.add(<String, dynamic>{
      'profile': Map<String, dynamic>.from(profile),
      'action': action,
      'photoIndex': _photoIndex,
      'profileIndex': _index,
      'savedAt': DateTime.now().millisecondsSinceEpoch,
    });

    if (_swipeHistory.length > 30) {
      _swipeHistory.removeAt(0);
    }
  }

  Future<void> _animateBack() async {
    _cardAnimation = Tween<Offset>(begin: _dragOffset, end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _cardController, curve: Curves.easeOutCubic),
        );

    await _cardController.forward(from: 0);
  }

  Future<void> _animateOutAndRun({required bool like}) async {
    final current = _profile;
    if (current == null || _liking) return;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final target = Offset(like ? screenWidth * 1.25 : -screenWidth * 1.25, 80);

    _cardAnimation = Tween<Offset>(begin: _dragOffset, end: target).animate(
      CurvedAnimation(
        parent: _cardController,
        curve: Curves.easeInOutCubicEmphasized,
      ),
    );

    await _cardController.forward(from: 0);

    if (like) {
      await _likeProfile(current);
    } else {
      await _passProfile(current);
    }
  }

  Future<void> _passProfile(Map<String, dynamic> profile) async {
    final id = _userId(profile);
    if (id.isEmpty) return;

    _saveHistory(profile, 'pass');

    setState(() {
      _index++;
      _photoIndex = 0;
      _dragOffset = Offset.zero;
    });

    _recordProfileView();

    try {
      await _discoverService.passUser(id);
    } catch (_) {
      _showMessage('Could not save pass.');
    }
  }

  Future<void> _likeProfile(Map<String, dynamic> profile) async {
    final id = _userId(profile);
    if (id.isEmpty || _liking) return;

    try {
      setState(() => _liking = true);

      final result = await _discoverService.likeUser(id);

      if (!mounted) return;

      if (result['limitReached'] == true) {
        setState(() => _dragOffset = Offset.zero);
        _showMessage('Daily like limit reached.');
        return;
      }

      _saveHistory(profile, 'like');

      setState(() {
        _index++;
        _photoIndex = 0;
        _dragOffset = Offset.zero;
      });

      _recordProfileView();

      if (result['matched'] == true) {
        await _showMatchDialog(
          chatId: result['chatId'].toString(),
          otherUserId: id,
          name: _name(profile),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _dragOffset = Offset.zero);
      _showMessage('Like failed.');
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  Future<void> _handleSuperLike() async {
    final profile = _profile;
    if (profile == null || _liking) return;

    final id = _userId(profile);
    if (id.isEmpty) return;

    try {
      setState(() => _liking = true);

      final result = await _discoverService.superLikeUser(id);

      if (!mounted) return;

      if (result['limitReached'] == true) {
        _showMessage('Daily like limit reached.');
        return;
      }

      _saveHistory(profile, 'superLike');

      setState(() {
        _index++;
        _photoIndex = 0;
        _dragOffset = Offset.zero;
      });

      _recordProfileView();

      if (result['matched'] == true) {
        await _showMatchDialog(
          chatId: result['chatId'].toString(),
          otherUserId: id,
          name: _name(profile),
        );
      } else {
        _showMessage('Super Like sent.');
      }
    } catch (_) {
      _showMessage('Super Like failed.');
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  Future<void> _undoRemoteDiscoverAction(String previousAction) async {
    try {
      await _discoverService.rewindLastAction();

      debugPrint('ZENYA REWIND: removed remote action: $previousAction');
    } catch (error, stackTrace) {
      debugPrint('ZENYA REMOTE REWIND ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _handleRewind() async {
    if (_rewinding || _liking) return;

    if (_swipeHistory.isEmpty) {
      HapticFeedback.lightImpact();
      _showMessage('Nothing to rewind yet.', isError: false);
      return;
    }

    setState(() {
      _rewinding = true;
    });

    final historyItem = _swipeHistory.removeLast();

    final rawProfile = historyItem['profile'];

    if (rawProfile is! Map) {
      if (mounted) {
        setState(() {
          _rewinding = false;
        });
      }

      _showMessage('Could not restore that profile.', isError: true);
      return;
    }

    final restoredProfile = Map<String, dynamic>.from(rawProfile);

    final restoredUserId = _userId(restoredProfile);

    final savedPhotoIndex = (historyItem['photoIndex'] as num?)?.toInt() ?? 0;

    final savedProfileIndex = (historyItem['profileIndex'] as num?)?.toInt();

    final previousAction = historyItem['action']?.toString() ?? '';

    try {
      await HapticFeedback.mediumImpact();

      if (!mounted) return;

      var restoreIndex = savedProfileIndex ?? (_index - 1);

      restoreIndex = restoreIndex.clamp(0, _profiles.length);

      final existingIndex = _profiles.indexWhere(
        (profile) => _userId(profile) == restoredUserId,
      );

      setState(() {
        if (existingIndex >= 0) {
          restoreIndex = existingIndex;
        } else {
          _profiles.insert(restoreIndex, restoredProfile);
        }

        _index = restoreIndex;

        final photoCount = _profilePhotos(restoredProfile).length;

        _photoIndex = photoCount == 0
            ? 0
            : savedPhotoIndex.clamp(0, photoCount - 1);

        // Begin off-screen so the restored profile slides back naturally.
        final screenWidth = MediaQuery.sizeOf(context).width;

        _dragOffset = Offset(
          previousAction == 'pass' ? -screenWidth * 0.32 : screenWidth * 0.32,
          18,
        );
      });

      // Restore the interface first. Firestore cleanup happens afterwards.
      await _animateBack();

      if (!mounted) return;

      setState(() {
        _dragOffset = Offset.zero;
      });

      unawaited(_undoRemoteDiscoverAction(previousAction));

      unawaited(_recordProfileView());
    } catch (error, stackTrace) {
      debugPrint('ZENYA REWIND ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        setState(() {
          _dragOffset = Offset.zero;
        });

        _showMessage(
          'The profile was restored, but the previous action may not have been removed.',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _rewinding = false;
        });
      }
    }
  }

  Future<void> _showMatchDialog({
    required String chatId,
    required String otherUserId,
    required String name,
  }) async {
    final goChat = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: ZenyaColors.surface,
          title: const Text(
            "It's a match! 🎉",
            style: TextStyle(
              color: ZenyaColors.text,
              fontWeight: FontWeight.w900,
            ),
          ),
          content: Text(
            'You and $name can now start chatting.',
            style: const TextStyle(color: ZenyaColors.textMuted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Message'),
            ),
          ],
        );
      },
    );

    if (goChat == true && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            chatId: chatId,
            otherUserId: otherUserId,
            name: name,
          ),
        ),
      );
    }
  }

  Future<void> _openPublicProfile(Map<String, dynamic> profile) async {
    final userId = _userId(profile);

    if (userId.isEmpty) {
      _showMessage('This profile is unavailable.');
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            PublicProfileScreen(userId: userId, initialProfile: profile),
      ),
    );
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

  String _userId(Map<String, dynamic> user) =>
      _firstText([user['id'], user['uid'], user['userId']]);

  String _name(Map<String, dynamic> user) =>
      _firstText([user['displayName'], user['firstName'], 'Unknown']);

  String _text(dynamic value) => value?.toString() ?? '';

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
    if (value is Iterable) return value.map((item) => item.toString()).toList();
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

    final raw = user['photos'];
    if (raw is Iterable) {
      for (final item in raw) {
        if (item is String) {
          add(item);
        } else if (item is Map) {
          add(item['photoUrl'] ?? item['url'] ?? item['uri']);
        }
      }
    }

    return photos;
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted || message.trim().isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(18, 0, 18, 104),
          elevation: 8,
          duration: const Duration(milliseconds: 1800),
          backgroundColor: isError ? const Color(0xFF2B1823) : ZenyaColors.text,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          content: Row(
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final nextProfile = _nextProfile;
    final screenSize = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: ZenyaColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(onFilter: () => setState(() => _filterVisible = true)),
            _CategoryTabs(onOpen: _openDiscoverSection),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: ZenyaColors.primary,
                      ),
                    )
                  : profile == null
                  ? _EmptyDiscover(
                      onReset: _resetFilters,
                      onReload: _loadProfiles,
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cardHeight = constraints.maxHeight - 86;
                        final safeCardHeight = cardHeight.clamp(
                          420.0,
                          screenSize.height * 0.72,
                        );

                        return Stack(
                          alignment: Alignment.topCenter,
                          children: [
                            Positioned(
                              top: 6,
                              left: 16,
                              right: 16,
                              height: safeCardHeight,
                              child: Stack(
                                children: [
                                  if (nextProfile != null)
                                    Positioned.fill(
                                      child: Transform.scale(
                                        scale: 0.965,
                                        alignment: Alignment.bottomCenter,
                                        child: Opacity(
                                          opacity: 0.72,
                                          child: _ProfileCard(
                                            profile: nextProfile,
                                            photos: _profilePhotos(nextProfile),
                                            photoIndex: 0,
                                            currentPhoto:
                                                _profilePhotos(
                                                  nextProfile,
                                                ).isEmpty
                                                ? ''
                                                : _profilePhotos(
                                                    nextProfile,
                                                  ).first,
                                            name: _name(nextProfile),
                                            verified: _isVerified(nextProfile),
                                            meta:
                                                '${_firstText([nextProfile['gender'], 'User'])} · ${_asFirstText(nextProfile['sexuality'])}',
                                            bio: _firstText([
                                              nextProfile['bio'],
                                              nextProfile['about'],
                                            ]),
                                            dimmed: true,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Positioned.fill(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onPanUpdate: _liking
                                          ? null
                                          : (details) {
                                              setState(() {
                                                _dragOffset += details.delta;
                                              });
                                            },
                                      onPanEnd: _liking
                                          ? null
                                          : (details) async {
                                              final velocity = details
                                                  .velocity
                                                  .pixelsPerSecond
                                                  .dx;

                                              if (_dragOffset.dx > 105 ||
                                                  velocity > 850) {
                                                await _animateOutAndRun(
                                                  like: true,
                                                );
                                              } else if (_dragOffset.dx <
                                                      -105 ||
                                                  velocity < -850) {
                                                await _animateOutAndRun(
                                                  like: false,
                                                );
                                              } else {
                                                await _animateBack();
                                              }
                                            },
                                      child: Transform.translate(
                                        offset: _dragOffset,
                                        child: Transform.rotate(
                                          angle: (_dragOffset.dx / 1100).clamp(
                                            -0.16,
                                            0.16,
                                          ),
                                          alignment: Alignment.bottomCenter,
                                          child: Transform.scale(
                                            scale: 1 - (_progress * 0.018),
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                _ProfileCard(
                                                  profile: profile,
                                                  photos: _profilePhotos(
                                                    profile,
                                                  ),
                                                  photoIndex: _photoIndex,
                                                  currentPhoto:
                                                      _profilePhotos(
                                                        profile,
                                                      ).isEmpty
                                                      ? ''
                                                      : _profilePhotos(
                                                          profile,
                                                        )[_photoIndex],
                                                  name: _name(profile),
                                                  verified: _isVerified(
                                                    profile,
                                                  ),
                                                  meta:
                                                      '${_firstText([profile['gender'], 'User'])} · ${_asFirstText(profile['sexuality'])}',
                                                  bio: _firstText([
                                                    profile['bio'],
                                                    profile['about'],
                                                  ]),
                                                  onPreviousPhoto:
                                                      _previousPhoto,
                                                  onNextPhoto: _nextPhoto,
                                                  onOpenProfile: () =>
                                                      _openPublicProfile(
                                                        profile,
                                                      ),
                                                  onPhotoChanged: (index) {
                                                    if (!mounted) return;

                                                    setState(() {
                                                      _photoIndex = index;
                                                    });
                                                  },
                                                ),
                                                if (_progress > 0.02)
                                                  _SwipeOverlay(
                                                    progress: _progress,
                                                    like: _isLikeSwipe,
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 8,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _ActionButton(
                                    icon: Icons.replay_rounded,
                                    label: _rewinding ? 'Restoring' : 'Rewind',
                                    loading: _rewinding,
                                    onTap: _rewinding || _liking
                                        ? null
                                        : _handleRewind,
                                  ),
                                  const SizedBox(width: 22),
                                  _ActionButton(
                                    icon: Icons.bolt_rounded,
                                    label: 'Super Like',
                                    featured: true,
                                    loading: _liking,
                                    onTap: _handleSuperLike,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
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
              onGender: (value) => setState(() => _selectedGender = value),
              onAge: (value) => setState(() => _selectedAge = value),
              onCountry: (value) => setState(() => _selectedCountry = value),
              onDesire: (value) => setState(() => _selectedDesire = value),
              onClose: () => setState(() => _filterVisible = false),
              onReset: _resetFilters,
              onApply: _applyFilters,
            )
          : null,
    );
  }

  Future<void> _openDiscoverSection(int index) async {
    final Widget screen;

    if (index == 0) {
      screen = const SpanksScreen();
    } else if (index == 1) {
      screen = const KinkstersScreen();
    } else if (index == 2) {
      screen = const KinkyAdsScreen();
    } else {
      screen = const LocationFilterScreen();
    }

    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onFilter});

  final VoidCallback onFilter;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Discover', style: ZenyaText.pageTitle),
                SizedBox(height: 3),
                Text(
                  'Find someone who matches your energy.',
                  style: ZenyaText.muted,
                ),
              ],
            ),
          ),
          Material(
            color: ZenyaColors.surface,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              onTap: onFilter,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: ZenyaColors.border),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: ZenyaColors.primary,
                  size: 23,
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
  const _CategoryTabs({required this.onOpen});

  final void Function(int index) onOpen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 104,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _DiscoverScreenState._tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final item = _DiscoverScreenState._tabs[index];

          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => onOpen(index),
              borderRadius: BorderRadius.circular(22),
              child: Ink(
                width: 92,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                decoration: BoxDecoration(
                  color: ZenyaColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: ZenyaColors.border),
                  boxShadow: ZenyaShadows.soft,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: ZenyaColors.primary.withValues(alpha: 0.09),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        item['icon'] as IconData,
                        color: ZenyaColors.primary,
                        size: 19,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item['label'].toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: ZenyaColors.text,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.profile,
    required this.photos,
    required this.photoIndex,
    required this.currentPhoto,
    required this.name,
    required this.verified,
    required this.meta,
    required this.bio,
    this.onPreviousPhoto,
    this.onNextPhoto,
    this.onOpenProfile,
    this.onPhotoChanged,
    this.dimmed = false,
  });

  final Map<String, dynamic> profile;
  final List<String> photos;
  final int photoIndex;
  final String currentPhoto;
  final String name;
  final bool verified;
  final String meta;
  final String bio;
  final VoidCallback? onPreviousPhoto;
  final VoidCallback? onNextPhoto;
  final VoidCallback? onOpenProfile;
  final ValueChanged<int>? onPhotoChanged;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: dimmed ? 0.975 : 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (currentPhoto.isNotEmpty)
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: Image.network(
                  currentPhoto,
                  key: ValueKey<String>(currentPhoto),
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (_, __, ___) {
                    return Container(
                      color: ZenyaColors.surface,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.person_rounded,
                        color: ZenyaColors.primary,
                        size: 86,
                      ),
                    );
                  },
                ),
              )
            else
              Container(
                color: ZenyaColors.surface,
                alignment: Alignment.center,
                child: Text(
                  name.isEmpty ? 'Z' : name[0].toUpperCase(),
                  style: const TextStyle(
                    color: ZenyaColors.primary,
                    fontSize: 86,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            if (dimmed)
              ColorFiltered(
                colorFilter: const ColorFilter.matrix([
                  0.2126,
                  0.7152,
                  0.0722,
                  0,
                  0,
                  0.2126,
                  0.7152,
                  0.0722,
                  0,
                  0,
                  0.2126,
                  0.7152,
                  0.0722,
                  0,
                  0,
                  0,
                  0,
                  0,
                  1,
                  0,
                ]),
                child: Container(color: Colors.black.withValues(alpha: 0.20)),
              ),
            if (!dimmed)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: 150,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragEnd: (details) {
                    final velocity = details.primaryVelocity ?? 0;

                    if (velocity < -120) {
                      onNextPhoto?.call();
                    } else if (velocity > 120) {
                      onPreviousPhoto?.call();
                    }
                  },
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: onPreviousPhoto,
                        ),
                      ),
                      Expanded(
                        flex: 4,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: onOpenProfile,
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: onNextPhoto,
                        ),
                      ),
                    ],
                  ),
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
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      decoration: BoxDecoration(
                        color: i == photoIndex
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.34),
                        borderRadius: BorderRadius.circular(99),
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
                      ZenyaColors.overlayStrong,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 126,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: dimmed ? null : onOpenProfile,
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            '$name${profile['age'] != null ? ', ${profile['age']}y.o.' : ''}',
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.7,
                              shadows: [
                                Shadow(color: Colors.black54, blurRadius: 10),
                              ],
                            ),
                          ),
                        ),
                        if (verified) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 22,
                            height: 22,
                            decoration: const BoxDecoration(
                              color: ZenyaColors.verified,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 15,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      meta,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
                      ),
                    ),
                    if (bio.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        bio,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.86),
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 8),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwipeOverlay extends StatelessWidget {
  const _SwipeOverlay({required this.progress, required this.like});

  final double progress;
  final bool like;

  @override
  Widget build(BuildContext context) {
    final accent = like ? ZenyaColors.success : ZenyaColors.danger;
    final alignment = like ? Alignment.topLeft : Alignment.topRight;

    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: like ? Alignment.centerLeft : Alignment.centerRight,
                end: like ? Alignment.centerRight : Alignment.centerLeft,
                colors: [accent.withValues(alpha: 0.25), Colors.transparent],
              ),
            ),
            padding: const EdgeInsets.fromLTRB(24, 52, 24, 0),
            alignment: alignment,
            child: Transform.scale(
              scale: 0.82 + (progress * 0.18),
              child: Transform.rotate(
                angle: like ? -0.12 : 0.12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: accent, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.22),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        like ? Icons.favorite_rounded : Icons.close_rounded,
                        color: accent,
                        size: 24,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        like ? 'LIKE' : 'PASS',
                        style: TextStyle(
                          color: accent,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.featured = false,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool featured;
  final bool loading;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.loading ? null : (_) => setState(() => _pressed = true),
      onTapCancel: widget.loading
          ? null
          : () => setState(() => _pressed = false),
      onTapUp: widget.loading
          ? null
          : (_) {
              setState(() => _pressed = false);
              widget.onTap?.call();
            },
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: widget.featured ? 70 : 62,
          height: widget.featured ? 70 : 62,
          decoration: BoxDecoration(
            gradient: widget.featured ? ZenyaColors.primaryGradient : null,
            color: widget.featured ? null : ZenyaColors.surface,
            shape: BoxShape.circle,
            border: widget.featured
                ? null
                : Border.all(color: ZenyaColors.border),
            boxShadow: widget.featured ? ZenyaShadows.glow : ZenyaShadows.card,
          ),
          child: widget.loading
              ? const Center(
                  child: SizedBox(
                    width: 23,
                    height: 23,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  ),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      widget.icon,
                      color: widget.featured
                          ? Colors.white
                          : ZenyaColors.primary,
                      size: widget.featured ? 27 : 24,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: widget.featured
                            ? Colors.white
                            : ZenyaColors.text,
                        fontSize: widget.featured ? 8.5 : 8.8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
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
              color: ZenyaColors.text,
              fontSize: 26,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Try changing your filters or reload.',
            textAlign: TextAlign.center,
            style: TextStyle(color: ZenyaColors.textMuted),
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: onReset, child: const Text('Reset Filters')),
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
        color: ZenyaColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
        border: Border(top: BorderSide(color: ZenyaColors.border)),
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
                      color: ZenyaColors.text,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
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
                color: ZenyaColors.text,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: cityController,
              decoration: const InputDecoration(hintText: 'Example: Melbourne'),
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
              color: ZenyaColors.text,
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
                        ? ZenyaColors.primary.withValues(alpha: 0.18)
                        : ZenyaColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active ? ZenyaColors.primary : ZenyaColors.border,
                    ),
                  ),
                  child: Text(
                    option,
                    style: TextStyle(
                      color: active ? ZenyaColors.text : ZenyaColors.textMuted,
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
