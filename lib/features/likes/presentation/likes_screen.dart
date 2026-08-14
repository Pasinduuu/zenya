import 'dart:ui';

// ignore_for_file: unused_element, unused_field

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/yezor_theme.dart';
import '../../../shared/ui/yezor_components.dart';

import '../../chats/presentation/chat_room_screen.dart';
import '../../premium/presentation/premium_screen.dart';

class LikesScreen extends StatefulWidget {
  const LikesScreen({super.key});

  @override
  State<LikesScreen> createState() => _LikesScreenState();
}

class _LikesScreenState extends State<LikesScreen> {
  static const background = YezorColors.background;
  static const surface = YezorColors.surface;
  static const card = YezorColors.card;
  static const border = YezorColors.border;
  static const primary = YezorColors.primary;
  static const muted = YezorColors.textMuted;

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;

  bool _loading = true;
  bool _actionLoading = false;
  bool _hasLikesAccess = false;

  List<Map<String, dynamic>> _likedUsers = [];
  List<String> _blockedIds = [];
  Map<String, dynamic>? _selectedUser;

  String get _uid => _auth.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _loadLikes();
  }

  Future<void> _loadLikes() async {
    if (_uid.isEmpty) return;

    try {
      setState(() => _loading = true);

      final results = await Future.wait([_canSeeLikes(), _loadBlockedUsers()]);

      _hasLikesAccess = results[0] as bool;
      _blockedIds = results[1] as List<String>;

      final likesSnap = await _db
          .collection('likes')
          .where('toUserId', isEqualTo: _uid)
          .get();

      final Map<String, Map<String, dynamic>> likesByUserId = {};

      for (final likeDoc in likesSnap.docs) {
        final like = likeDoc.data();

        if (like['status'] != null && like['status'] != 'active') continue;

        final fromUserId = like['fromUserId']?.toString() ?? '';
        if (fromUserId.isEmpty) continue;
        if (_blockedIds.contains(fromUserId)) continue;

        likesByUserId[fromUserId] = {
          'likeId': likeDoc.id,
          'likedAt': like['createdAt'],
        };
      }

      final userIds = likesByUserId.keys.toList();
      final users = <Map<String, dynamic>>[];

      for (var i = 0; i < userIds.length; i += 10) {
        final batchIds = userIds.skip(i).take(10).toList();

        final usersSnap = await _db
            .collection('users')
            .where(FieldPath.documentId, whereIn: batchIds)
            .get();

        for (final userDoc in usersSnap.docs) {
          final likeMeta = likesByUserId[userDoc.id] ?? {};

          users.add({
            'id': userDoc.id,
            'uid': userDoc.id,
            'likeId': likeMeta['likeId'],
            'likedAt': likeMeta['likedAt'],
            ...userDoc.data(),
          });
        }
      }

      users.sort((a, b) {
        final aTime = a['likedAt'];
        final bTime = b['likedAt'];

        if (aTime is Timestamp && bTime is Timestamp) {
          return bTime.compareTo(aTime);
        }

        return 0;
      });

      if (!mounted) return;

      setState(() {
        _likedUsers = users;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not load likes.');
    }
  }

  Future<bool> _canSeeLikes() async {
    final snap = await _db.collection('users').doc(_uid).get();
    final user = snap.data() ?? {};

    final subscriptionTier =
        user['subscriptionTier']?.toString().toLowerCase() ?? '';

    final premiumTier = user['premiumTier']?.toString().toLowerCase() ?? '';

    return user['premium'] == true ||
        user['isPremium'] == true ||
        subscriptionTier == 'premium' ||
        subscriptionTier == 'premiumplus' ||
        subscriptionTier == 'vip' ||
        premiumTier == 'premium' ||
        premiumTier == 'premiumplus' ||
        premiumTier == 'gold' ||
        premiumTier == 'vip';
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

  Future<Map<String, dynamic>> _likeUser(String otherUserId) async {
    await _db.collection('likes').doc('${_uid}_$otherUserId').set({
      'fromUserId': _uid,
      'toUserId': otherUserId,
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final reverse = await _db
        .collection('likes')
        .doc('${otherUserId}_$_uid')
        .get();

    if (!reverse.exists) return {'matched': false};

    final chatId = _stablePairId(_uid, otherUserId);

    await _db.collection('matches').doc(chatId).set({
      'matchId': chatId,
      'chatId': chatId,
      'users': [_uid, otherUserId],
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
      'lastMessageAt': null,
    }, SetOptions(merge: true));

    await _db.collection('chats').doc(chatId).set({
      'chatId': chatId,
      'users': [_uid, otherUserId],
      'createdAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
      'lastMessageAt': null,
      'typing': {_uid: false, otherUserId: false},
      'unreadCounts': {_uid: 0, otherUserId: 0},
    }, SetOptions(merge: true));

    return {'matched': true, 'chatId': chatId};
  }

  Future<void> _passIncomingLike(Map<String, dynamic> user) async {
    final fromUserId = _userId(user);
    if (fromUserId.isEmpty) return;

    await _db.collection('likes').doc('${fromUserId}_$_uid').set({
      'status': 'passed',
      'passedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _handleLikeBack(Map<String, dynamic> user) async {
    if (!_hasLikesAccess) {
      _showMessage('Premium required to unlock likes.');
      return;
    }

    final likedUserId = _userId(user);
    if (likedUserId.isEmpty) return;

    if (_blockedIds.contains(likedUserId)) {
      _showMessage('You cannot like this user.');
      return;
    }

    try {
      setState(() => _actionLoading = true);

      final result = await _likeUser(likedUserId);

      setState(() => _selectedUser = null);
      await _loadLikes();

      if (result['matched'] == true && mounted) {
        final goChat = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: surface,
            title: const Text(
              "It's a match! 🎉",
              style: YezorText.sectionTitle,
            ),
            content: Text(
              'You and ${_name(user)} can now message each other.',
              style: const TextStyle(color: muted),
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
          ),
        );

        if (goChat == true && mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatRoomScreen(
                chatId: result['chatId'].toString(),
                otherUserId: likedUserId,
                name: _name(user),
              ),
            ),
          );
        }
      } else {
        _showMessage('Liked.');
      }
    } catch (_) {
      _showMessage('Like failed.');
    } finally {
      if (mounted) setState(() => _actionLoading = false);
    }
  }

  Future<void> _handlePass(Map<String, dynamic> user) async {
    if (!_hasLikesAccess) {
      _showMessage('Premium required to unlock likes.');
      return;
    }

    try {
      setState(() => _actionLoading = true);
      await _passIncomingLike(user);
      setState(() => _selectedUser = null);
      await _loadLikes();
    } catch (_) {
      _showMessage('Pass failed.');
    } finally {
      if (mounted) setState(() => _actionLoading = false);
    }
  }

  String _stablePairId(String a, String b) {
    final ids = [a, b]..sort();
    return ids.join('_');
  }

  String _userId(Map<String, dynamic> user) {
    return _firstText([user['uid'], user['id']]);
  }

  String _name(Map<String, dynamic> user) {
    return _firstText([user['displayName'], user['firstName'], 'User']);
  }

  String _mainPhoto(Map<String, dynamic> user) {
    final main = _text(user['mainPhotoUrl']);
    if (main.isNotEmpty) return main;

    final photo = _text(user['photoUrl']);
    if (photo.isNotEmpty) return photo;

    final photos = user['photos'];
    if (photos is List && photos.isNotEmpty) {
      for (final item in photos) {
        if (item is Map && item['isMain'] == true) {
          final url = _text(item['photoUrl'] ?? item['url'] ?? item['uri']);
          if (url.isNotEmpty) return url;
        }
      }

      final first = photos.first;
      if (first is String) return first;
      if (first is Map) {
        return _text(first['photoUrl'] ?? first['url'] ?? first['uri']);
      }
    }

    return '';
  }

  String _meta(Map<String, dynamic> user) {
    final gender = _firstText([user['gender'], 'User']);
    final age = _text(user['age']).isEmpty ? '? y.o.' : '${user['age']} y.o.';
    final city = _firstText([user['city'], 'Nearby']);
    return '$gender • $age • $city';
  }

  String _asText(dynamic value) {
    if (value is Iterable) {
      final list = value.map((e) => e.toString()).where((e) => e.isNotEmpty);
      return list.isEmpty ? 'Not added' : list.join(', ');
    }

    final text = _text(value);
    return text.isEmpty ? 'Not added' : text;
  }

  List<String> _asArray(dynamic value) {
    if (value is Iterable) return value.map((e) => e.toString()).toList();
    final text = _text(value);
    return text.isEmpty ? [] : [text];
  }

  bool _verified(Map<String, dynamic> user) {
    return user['verified'] == true ||
        user['idVerificationCompleted'] == true ||
        _text(user['verificationStatus']).toLowerCase() == 'approved';
  }

  String _text(dynamic value) => value?.toString() ?? '';

  String _firstText(List<dynamic> values) {
    for (final value in values) {
      final text = _text(value).trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  void _openUser(Map<String, dynamic> user) {
    if (!_hasLikesAccess) {
      _showMessage('Upgrade to Yezor Premium to reveal likes.');
      return;
    }

    setState(() => _selectedUser = user);
  }

  Future<void> _openPremium() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));

    if (!mounted) return;

    await _loadLikes();
  }

  void _goDiscover() {
    Navigator.of(context).pushReplacementNamed('/discover');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(backgroundColor: surface, content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YezorColors.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: YezorColors.primary,
          onRefresh: _loadLikes,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: YezorHeader(
                    title: 'Likes',
                    subtitle: _likedUsers.isEmpty
                        ? 'Connections start with a spark.'
                        : '${_likedUsers.length} people are curious about you.',
                    trailing: YezorIconButton(
                      icon: Icons.refresh_rounded,
                      onTap: _loadLikes,
                    ),
                  ),
                ),
              ),
              if (_loading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: YezorColors.primary,
                    ),
                  ),
                )
              else if (_likedUsers.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 24, 18, 110),
                    child: _ModernEmptyLikes(onDiscover: _goDiscover),
                  ),
                )
              else if (!_hasLikesAccess)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 120),
                  sliver: SliverToBoxAdapter(
                    child: _LockedLikes(
                      users: _likedUsers,
                      actionLoading: _actionLoading,
                      onUnlock: _openPremium,
                      onOpen: _openUser,
                      onLike: _handleLikeBack,
                      onPass: _handlePass,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 120),
                  sliver: SliverToBoxAdapter(
                    child: _UnlockedLikes(
                      users: _likedUsers,
                      actionLoading: _actionLoading,
                      onOpen: _openUser,
                      onLike: _handleLikeBack,
                      onPass: _handlePass,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModernEmptyLikes extends StatelessWidget {
  const _ModernEmptyLikes({required this.onDiscover});

  final VoidCallback onDiscover;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      YezorColors.primary.withValues(alpha: 0.18),
                      YezorColors.primary.withValues(alpha: 0.04),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  color: YezorColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: YezorColors.border),
                  boxShadow: YezorShadows.card,
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  color: YezorColors.primary,
                  size: 47,
                ),
              ),
              Positioned(top: 20, right: 24, child: _LikeSpark(size: 16)),
              Positioned(bottom: 26, left: 24, child: _LikeSpark(size: 11)),
            ],
          ),
          const SizedBox(height: 26),
          const Text(
            'No likes yet',
            textAlign: TextAlign.center,
            style: YezorText.pageTitle,
          ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Your next spark could be one swipe away. Discover people who match your energy.',
              textAlign: TextAlign.center,
              style: YezorText.muted,
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: 230,
            child: YezorGradientButton(
              label: 'Explore Discover',
              icon: Icons.auto_awesome_rounded,
              onTap: onDiscover,
            ),
          ),
        ],
      ),
    );
  }
}

class _LikeSpark extends StatelessWidget {
  const _LikeSpark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.auto_awesome_rounded,
      size: size,
      color: YezorColors.secondary,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Row(
        children: [
          const SizedBox(width: 38),
          const Expanded(
            child: Column(
              children: [
                Text(
                  'Likes',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'People who already liked you',
                  style: TextStyle(
                    color: _LikesScreenState.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onRefresh,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _LikesScreenState.surface,
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: _LikesScreenState.border),
              ),
              alignment: Alignment.center,
              child: const Text(
                '↻',
                style: TextStyle(
                  color: _LikesScreenState.primary,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLikes extends StatelessWidget {
  const _EmptyLikes({required this.onDiscover});

  final VoidCallback onDiscover;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(34, 0, 34, 115),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: _LikesScreenState.primary.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: _LikesScreenState.primary),
            ),
            alignment: Alignment.center,
            child: const Text(
              '♡',
              style: TextStyle(
                color: _LikesScreenState.primary,
                fontSize: 56,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'No likes yet',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Keep exploring. When someone likes your profile, they will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _LikesScreenState.muted, height: 1.5),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: onDiscover,
            style: FilledButton.styleFrom(
              backgroundColor: _LikesScreenState.primary,
              foregroundColor: Colors.black,
            ),
            child: const Text('Go to Discover'),
          ),
        ],
      ),
    );
  }
}

class _LockedLikes extends StatelessWidget {
  const _LockedLikes({
    required this.users,
    required this.actionLoading,
    required this.onUnlock,
    required this.onOpen,
    required this.onLike,
    required this.onPass,
  });

  final List<Map<String, dynamic>> users;
  final bool actionLoading;
  final VoidCallback onUnlock;
  final void Function(Map<String, dynamic> user) onOpen;
  final Future<void> Function(Map<String, dynamic> user) onLike;
  final Future<void> Function(Map<String, dynamic> user) onPass;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        YezorCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  gradient: YezorColors.primaryGradient,
                  shape: BoxShape.circle,
                  boxShadow: YezorShadows.glow,
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Unlock your likes',
                textAlign: TextAlign.center,
                style: YezorText.sectionTitle,
              ),
              const SizedBox(height: 8),
              const Text(
                'See everyone who already liked you and match faster.',
                textAlign: TextAlign.center,
                style: YezorText.muted,
              ),
              const SizedBox(height: 22),
              YezorGradientButton(
                label: 'Unlock Likes',
                icon: Icons.auto_awesome_rounded,
                onTap: onUnlock,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _LikesGrid(
          users: users,
          locked: true,
          actionLoading: actionLoading,
          onOpen: onOpen,
          onLike: onLike,
          onPass: onPass,
        ),
      ],
    );
  }
}

class _UnlockedLikes extends StatelessWidget {
  const _UnlockedLikes({
    required this.users,
    required this.actionLoading,
    required this.onOpen,
    required this.onLike,
    required this.onPass,
  });

  final List<Map<String, dynamic>> users;
  final bool actionLoading;
  final void Function(Map<String, dynamic> user) onOpen;
  final Future<void> Function(Map<String, dynamic> user) onLike;
  final Future<void> Function(Map<String, dynamic> user) onPass;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        YezorCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: YezorColors.primary.withValues(alpha: 0.11),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  color: YezorColors.primary,
                  size: 27,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  '${users.length} ${users.length == 1 ? 'person likes' : 'people like'} you',
                  style: YezorText.cardTitle,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _LikesGrid(
          users: users,
          locked: false,
          actionLoading: actionLoading,
          onOpen: onOpen,
          onLike: onLike,
          onPass: onPass,
        ),
      ],
    );
  }
}

class _LikesGrid extends StatelessWidget {
  const _LikesGrid({
    required this.users,
    required this.locked,
    required this.actionLoading,
    required this.onOpen,
    required this.onLike,
    required this.onPass,
  });

  final List<Map<String, dynamic>> users;
  final bool locked;
  final bool actionLoading;
  final void Function(Map<String, dynamic> user) onOpen;
  final Future<void> Function(Map<String, dynamic> user) onLike;
  final Future<void> Function(Map<String, dynamic> user) onPass;

  String _name(Map<String, dynamic> user) {
    final values = [
      user['displayName'],
      user['fullName'],
      user['firstName'],
      'User',
    ];

    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }

    return 'User';
  }

  String _photo(Map<String, dynamic> user) {
    final mainPhoto = user['mainPhotoUrl'];
    if (mainPhoto is String && mainPhoto.trim().isNotEmpty) {
      return mainPhoto.trim();
    }

    final photoUrl = user['photoUrl'];
    if (photoUrl is String && photoUrl.trim().isNotEmpty) {
      return photoUrl.trim();
    }

    final photos = user['photos'];
    if (photos is List && photos.isNotEmpty) {
      final first = photos.first;

      if (first is String && first.trim().isNotEmpty) {
        return first.trim();
      }

      if (first is Map) {
        final nested = first['photoUrl'] ?? first['url'] ?? first['uri'];
        if (nested is String && nested.trim().isNotEmpty) {
          return nested.trim();
        }
      }
    }

    return '';
  }

  String _meta(Map<String, dynamic> user) {
    final age = user['age']?.toString() ?? '';
    final city = user['city']?.toString() ?? '';
    final gender = user['gender']?.toString() ?? '';

    final parts = [
      if (age.isNotEmpty) '$age y.o.',
      if (gender.isNotEmpty) gender,
      if (city.isNotEmpty) city,
    ];

    return parts.isEmpty ? 'Liked your profile' : parts.join(' • ');
  }

  bool _verified(Map<String, dynamic> user) {
    return user['verified'] == true ||
        user['idVerificationCompleted'] == true ||
        user['verificationStatus']?.toString().toLowerCase() == 'approved';
  }

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      itemCount: users.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (context, index) {
        final user = users[index];
        final name = _name(user);
        final photo = _photo(user);
        final verified = _verified(user);

        return GestureDetector(
          onTap: locked ? null : () => onOpen(user),
          child: Container(
            decoration: YezorBox.card,
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (photo.isNotEmpty)
                  locked
                      ? ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                          child: Opacity(
                            opacity: 0.16,
                            child: Image.network(
                              photo,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) {
                                return _LikeProfilePlaceholder(name: 'Someone');
                              },
                            ),
                          ),
                        )
                      : Image.network(
                          photo,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) {
                            return _LikeProfilePlaceholder(name: name);
                          },
                        )
                else
                  locked
                      ? const _LikeProfilePlaceholder(name: 'Someone')
                      : _LikeProfilePlaceholder(name: name),
                if (locked)
                  Positioned.fill(
                    child: Container(
                      color: YezorColors.background.withValues(alpha: 0.82),
                      child: Center(
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            gradient: YezorColors.primaryGradient,
                            shape: BoxShape.circle,
                            boxShadow: YezorShadows.glow,
                          ),
                          child: const Icon(
                            Icons.lock_rounded,
                            color: Colors.white,
                            size: 32,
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
                          Color(0x11000000),
                          Color(0xCC000000),
                        ],
                        stops: [0.45, 0.65, 1],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              locked ? 'Someone likes you' : name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          if (!locked && verified)
                            const Icon(
                              Icons.verified_rounded,
                              color: YezorColors.verified,
                              size: 18,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        locked ? 'Premium required to reveal' : _meta(user),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (!locked) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _MiniLikeAction(
                                icon: Icons.close_rounded,
                                loading: actionLoading,
                                onTap: () => onPass(user),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _MiniLikeAction(
                                icon: Icons.favorite_rounded,
                                featured: true,
                                loading: actionLoading,
                                onTap: () => onLike(user),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LikeProfilePlaceholder extends StatelessWidget {
  const _LikeProfilePlaceholder({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? 'Z' : name.trim()[0].toUpperCase();

    return Container(
      decoration: const BoxDecoration(gradient: YezorColors.softGradient),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: YezorColors.primary,
          fontSize: 54,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _MiniLikeAction extends StatelessWidget {
  const _MiniLikeAction({
    required this.icon,
    required this.onTap,
    this.featured = false,
    this.loading = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool featured;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        height: 38,
        decoration: BoxDecoration(
          color: featured ? YezorColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: featured ? YezorColors.primary : YezorColors.border,
          ),
        ),
        child: Icon(
          icon,
          color: featured ? Colors.white : YezorColors.text,
          size: 19,
        ),
      ),
    );
  }
}

class _UserModal extends StatelessWidget {
  const _UserModal({
    required this.user,
    required this.photo,
    required this.name,
    required this.meta,
    required this.verified,
    required this.asText,
    required this.asArray,
    required this.loading,
    required this.onClose,
    required this.onPass,
    required this.onLike,
  });

  final Map<String, dynamic> user;
  final String photo;
  final String name;
  final String meta;
  final bool verified;
  final String Function(dynamic) asText;
  final List<String> Function(dynamic) asArray;
  final bool loading;
  final VoidCallback onClose;
  final VoidCallback onPass;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    final chips = [
      ...asArray(user['lookingFor']),
      ...asArray(user['desires']),
    ].take(8).toList();

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.92,
      padding: const EdgeInsets.all(18),
      decoration: const BoxDecoration(
        color: _LikesScreenState.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
        border: Border(top: BorderSide(color: _LikesScreenState.border)),
      ),
      child: SafeArea(
        child: ListView(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: SizedBox(
                height: 430,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photo.isNotEmpty)
                      Image.network(photo, fit: BoxFit.cover)
                    else
                      Container(
                        color: _LikesScreenState.card,
                        alignment: Alignment.center,
                        child: Text(
                          name[0].toUpperCase(),
                          style: const TextStyle(
                            color: _LikesScreenState.primary,
                            fontSize: 90,
                            fontWeight: FontWeight.w900,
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
                              YezorColors.overlayStrong,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 18,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 30,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              if (verified) ...[
                                const SizedBox(width: 8),
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: const BoxDecoration(
                                    color: YezorColors.verified,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            meta,
                            style: const TextStyle(
                              color: _LikesScreenState.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _LikesScreenState.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _LikesScreenState.primary),
              ),
              child: const Row(
                children: [
                  Text(
                    '♥',
                    style: TextStyle(
                      color: _LikesScreenState.primary,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'This person liked your profile',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              user['bio']?.toString().isNotEmpty == true
                  ? user['bio'].toString()
                  : user['about']?.toString().isNotEmpty == true
                  ? user['about'].toString()
                  : 'No bio added yet.',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.5,
              ),
            ),
            _Info(label: 'Looking for', value: asText(user['lookingFor'])),
            _Info(label: 'Desires', value: asText(user['desires'])),
            _Info(label: 'Interests', value: asText(user['interests'])),
            _Info(label: 'Sexuality', value: asText(user['sexuality'])),
            _Info(
              label: 'Location',
              value:
                  '${user['city'] ?? 'Nearby'}${user['country'] != null ? ', ${user['country']}' : ''}',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: chips.map((chip) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: _LikesScreenState.surface,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: _LikesScreenState.border),
                  ),
                  child: Text(
                    chip,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: loading ? null : onPass,
                    child: Text(loading ? '...' : 'Pass'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: loading ? null : onLike,
                    style: FilledButton.styleFrom(
                      backgroundColor: _LikesScreenState.primary,
                      foregroundColor: Colors.black,
                    ),
                    child: Text(loading ? '...' : 'Like Back'),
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

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _LikesScreenState.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _LikesScreenState.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: _LikesScreenState.muted)),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
