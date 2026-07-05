import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/zenya_theme.dart';

import '../../chats/presentation/chat_room_screen.dart';

class LikesScreen extends StatefulWidget {
  const LikesScreen({super.key});

  @override
  State<LikesScreen> createState() => _LikesScreenState();
}

class _LikesScreenState extends State<LikesScreen> {
  static const background = ZenyaColors.background;
  static const surface = ZenyaColors.surface;
  static const card = ZenyaColors.card;
  static const border = ZenyaColors.border;
  static const primary = ZenyaColors.primary;
  static const muted = ZenyaColors.textMuted;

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

      _hasLikesAccess = await _canSeeLikes();
      _blockedIds = await _loadBlockedUsers();

      final likesSnap = await _db
          .collection('likes')
          .where('toUserId', isEqualTo: _uid)
          .get();

      final users = <Map<String, dynamic>>[];

      for (final likeDoc in likesSnap.docs) {
        final like = likeDoc.data();

        if (like['status'] != null && like['status'] != 'active') continue;

        final fromUserId = like['fromUserId']?.toString() ?? '';
        if (fromUserId.isEmpty) continue;
        if (_blockedIds.contains(fromUserId)) continue;

        final userSnap = await _db.collection('users').doc(fromUserId).get();

        if (userSnap.exists) {
          users.add({
            'id': userSnap.id,
            'uid': fromUserId,
            'likeId': likeDoc.id,
            'likedAt': like['createdAt'],
            ...?userSnap.data(),
          });
        }
      }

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

    return user['premium'] == true ||
        user['subscriptionTier'] == 'premium' ||
        user['subscriptionTier'] == 'premiumPlus' ||
        user['subscriptionTier'] == 'vip';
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
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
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
      _showMessage('Upgrade to Zenya Premium to reveal likes.');
      return;
    }

    setState(() => _selectedUser = user);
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
      backgroundColor: background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(onRefresh: _loadLikes),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: primary),
                    )
                  : _likedUsers.isEmpty
                  ? _EmptyLikes(onDiscover: _goDiscover)
                  : !_hasLikesAccess
                  ? _LockedLikes(
                      users: _likedUsers,
                      getPhoto: _mainPhoto,
                      onUnlock: () => _showMessage('Premium page coming next.'),
                    )
                  : _UnlockedLikes(
                      users: _likedUsers,
                      getPhoto: _mainPhoto,
                      name: _name,
                      meta: _meta,
                      verified: _verified,
                      onOpen: _openUser,
                    ),
            ),
          ],
        ),
      ),
      bottomSheet: _selectedUser == null
          ? null
          : _UserModal(
              user: _selectedUser!,
              photo: _mainPhoto(_selectedUser!),
              name: _name(_selectedUser!),
              meta: _meta(_selectedUser!),
              verified: _verified(_selectedUser!),
              asText: _asText,
              asArray: _asArray,
              loading: _actionLoading,
              onClose: () => setState(() => _selectedUser = null),
              onPass: () => _handlePass(_selectedUser!),
              onLike: () => _handleLikeBack(_selectedUser!),
            ),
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
    required this.getPhoto,
    required this.onUnlock,
  });

  final List<Map<String, dynamic>> users;
  final String Function(Map<String, dynamic>) getPhoto;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 125),
      children: [
        Container(
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(
            color: _LikesScreenState.card,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _LikesScreenState.border),
          ),
          child: Column(
            children: [
              const Text('🔒', style: TextStyle(fontSize: 42)),
              const SizedBox(height: 14),
              Text(
                '${users.length} people already liked you',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Upgrade to Zenya Premium to reveal everyone who liked your profile and match with them instantly.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _LikesScreenState.muted, height: 1.5),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: onUnlock,
                style: FilledButton.styleFrom(
                  backgroundColor: _LikesScreenState.primary,
                  foregroundColor: Colors.black,
                ),
                child: const Text('Unlock Likes'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _LikesGrid(
          users: users.take(6).toList(),
          locked: true,
          getPhoto: getPhoto,
          name: (_) => '?',
          meta: (_) => 'Premium',
          verified: (_) => false,
          onOpen: (_) => onUnlock(),
        ),
      ],
    );
  }
}

class _UnlockedLikes extends StatelessWidget {
  const _UnlockedLikes({
    required this.users,
    required this.getPhoto,
    required this.name,
    required this.meta,
    required this.verified,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> users;
  final String Function(Map<String, dynamic>) getPhoto;
  final String Function(Map<String, dynamic>) name;
  final String Function(Map<String, dynamic>) meta;
  final bool Function(Map<String, dynamic>) verified;
  final void Function(Map<String, dynamic>) onOpen;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 125),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          margin: const EdgeInsets.only(bottom: 18),
          decoration: BoxDecoration(
            color: _LikesScreenState.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _LikesScreenState.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      users.length.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      'people liked you',
                      style: TextStyle(
                        color: _LikesScreenState.muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: _LikesScreenState.primary,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text(
                  'Premium',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
        _LikesGrid(
          users: users,
          locked: false,
          getPhoto: getPhoto,
          name: name,
          meta: meta,
          verified: verified,
          onOpen: onOpen,
        ),
      ],
    );
  }
}

class _LikesGrid extends StatelessWidget {
  const _LikesGrid({
    required this.users,
    required this.locked,
    required this.getPhoto,
    required this.name,
    required this.meta,
    required this.verified,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> users;
  final bool locked;
  final String Function(Map<String, dynamic>) getPhoto;
  final String Function(Map<String, dynamic>) name;
  final String Function(Map<String, dynamic>) meta;
  final bool Function(Map<String, dynamic>) verified;
  final void Function(Map<String, dynamic>) onOpen;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: users.map((user) {
        final photo = getPhoto(user);

        return GestureDetector(
          onTap: () => onOpen(user),
          child: SizedBox(
            width: (MediaQuery.sizeOf(context).width - 48) / 2,
            height: 245,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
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
                        locked ? '?' : name(user)[0].toUpperCase(),
                        style: const TextStyle(
                          color: _LikesScreenState.primary,
                          fontSize: 64,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  if (locked)
                    Container(
                      color: Colors.black.withValues(alpha: 0.55),
                      alignment: Alignment.center,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('🔒', style: TextStyle(fontSize: 26)),
                          SizedBox(height: 6),
                          Text(
                            'Premium',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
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
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              color: _LikesScreenState.primary,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              '♥',
                              style: TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          if (verified(user))
                            Container(
                              width: 26,
                              height: 26,
                              decoration: const BoxDecoration(
                                color: ZenyaColors.verified,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 13,
                      right: 13,
                      bottom: 14,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name(user),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            meta(user),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _LikesScreenState.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }).toList(),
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
                              ZenyaColors.overlayStrong,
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
                                    color: ZenyaColors.verified,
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
