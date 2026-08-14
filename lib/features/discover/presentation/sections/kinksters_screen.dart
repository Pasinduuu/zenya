import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/yezor_theme.dart';
import '../../services/discover_service.dart';

class KinkstersScreen extends StatefulWidget {
  const KinkstersScreen({super.key});

  @override
  State<KinkstersScreen> createState() => _KinkstersScreenState();
}

class _KinkstersScreenState extends State<KinkstersScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final DiscoverService _discoverService = DiscoverService.instance;

  bool _loading = true;
  bool _liking = false;

  String _selectedCategory = 'Trending';

  List<Map<String, dynamic>> _users = [];

  String get _uid => _auth.currentUser?.uid ?? '';

  static const List<String> _categories = [
    'Trending',
    'Verified',
    'Online',
    'New',
    'Popular',
  ];

  @override
  void initState() {
    super.initState();
    _loadKinksters();
  }

  Future<void> _loadKinksters() async {
    if (_uid.isEmpty) {
      setState(() => _loading = false);
      return;
    }

    try {
      setState(() => _loading = true);

      final blockedIds = await _loadBlockedIds();
      final matchedIds = await _loadMatchedIds();
      final likesReceived = await _loadLikeCounts();
      final profileViews = await _loadProfileViewCounts();

      final usersSnap = await _db.collection('users').limit(200).get();

      final ranked = <Map<String, dynamic>>[];

      for (final doc in usersSnap.docs) {
        if (doc.id == _uid) continue;
        if (blockedIds.contains(doc.id)) continue;
        if (matchedIds.contains(doc.id)) continue;

        final user = {'id': doc.id, ...doc.data()};

        if (user['isHidden'] == true) continue;
        if (!_passesCategory(user)) continue;

        final score = _popularityScore(
          user,
          likesReceived[doc.id] ?? 0,
          profileViews[doc.id] ?? 0,
        );

        ranked.add({
          ...user,
          'popularityScore': score,
          'likesReceived': likesReceived[doc.id] ?? 0,
          'profileViews': profileViews[doc.id] ?? 0,
          'badges': _badges(
            user,
            likesReceived[doc.id] ?? 0,
            profileViews[doc.id] ?? 0,
          ),
        });
      }

      ranked.sort((a, b) {
        return (b['popularityScore'] as int).compareTo(
          a['popularityScore'] as int,
        );
      });

      if (!mounted) return;

      setState(() {
        _users = ranked.take(60).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not load Kinksters.');
    }
  }

  bool _passesCategory(Map<String, dynamic> user) {
    if (_selectedCategory == 'Verified') {
      return _verified(user);
    }

    if (_selectedCategory == 'Online') {
      return user['online'] == true || user['isOnline'] == true;
    }

    if (_selectedCategory == 'New') {
      return _isNew(user);
    }

    return true;
  }

  Future<Map<String, int>> _loadLikeCounts() async {
    final snap = await _db.collection('likes').limit(500).get();
    final counts = <String, int>{};

    for (final doc in snap.docs) {
      final data = doc.data();

      if (data['status'] != null && data['status'] != 'active') continue;

      final toUserId = _text(data['toUserId']);
      if (toUserId.isEmpty) continue;

      counts[toUserId] = (counts[toUserId] ?? 0) + 1;
    }

    return counts;
  }

  Future<Map<String, int>> _loadProfileViewCounts() async {
    final snap = await _db.collection('profileViews').limit(800).get();
    final counts = <String, int>{};

    for (final doc in snap.docs) {
      final data = doc.data();

      final profileUserId = _text(data['profileUserId']);
      if (profileUserId.isEmpty) continue;

      counts[profileUserId] = (counts[profileUserId] ?? 0) + 1;
    }

    return counts;
  }

  Future<List<String>> _loadBlockedIds() async {
    final snap = await _db.collection('users').doc(_uid).get();
    final data = snap.data() ?? {};

    final raw = data['blockedUserIds'];

    if (raw is Iterable) {
      return raw.map((e) => e.toString()).toList();
    }

    return <String>[];
  }

  Future<List<String>> _loadMatchedIds() async {
    final snap = await _db
        .collection('matches')
        .where('users', arrayContains: _uid)
        .get();

    final ids = <String>{};

    for (final doc in snap.docs) {
      final users = doc.data()['users'];

      if (users is Iterable) {
        for (final id in users) {
          final value = id.toString();
          if (value != _uid) ids.add(value);
        }
      }
    }

    return ids.toList();
  }

  int _popularityScore(
    Map<String, dynamic> user,
    int likesReceived,
    int profileViews,
  ) {
    var score = 0;

    score += min(likesReceived * 8, 40);
    score += min(profileViews * 2, 25);

    if (_verified(user)) score += 12;
    if (user['online'] == true || user['isOnline'] == true) score += 10;
    if (_isNew(user)) score += 8;
    if (_profileCompletion(user) >= 80) score += 10;

    return score.clamp(0, 100);
  }

  List<String> _badges(
    Map<String, dynamic> user,
    int likesReceived,
    int profileViews,
  ) {
    final badges = <String>[];

    if (_verified(user)) {
      badges.add('Verified');
    }

    if (user['online'] == true || user['isOnline'] == true) {
      badges.add('Online');
    }

    if (_isNew(user)) {
      badges.add('New');
    }

    if (likesReceived >= 5) {
      badges.add('Popular');
    }

    if (profileViews >= 10) {
      badges.add('Trending');
    }

    if (badges.isEmpty) {
      badges.add('Rising');
    }

    return badges.take(4).toList();
  }

  bool _verified(Map<String, dynamic> user) {
    return user['verified'] == true ||
        user['isVerified'] == true ||
        _text(user['verificationStatus']).toLowerCase() == 'approved';
  }

  bool _isNew(Map<String, dynamic> user) {
    final createdAt = user['createdAt'];

    if (createdAt is! Timestamp) return false;

    final days = DateTime.now().difference(createdAt.toDate()).inDays;

    return days <= 14;
  }

  int _profileCompletion(Map<String, dynamic> user) {
    final fields = [
      user['displayName'],
      user['age'],
      user['gender'],
      user['city'],
      user['bio'] ?? user['about'],
      user['lookingFor'],
      user['desires'],
      user['interests'],
      user['photos'],
    ];

    final completed = fields.where((value) {
      if (value == null) return false;
      if (value is String) return value.trim().isNotEmpty;
      if (value is Iterable) return value.isNotEmpty;
      return true;
    }).length;

    return ((completed / fields.length) * 100).round();
  }

  Future<void> _likeUser(Map<String, dynamic> user) async {
    if (_liking) return;

    final userId = _text(user['id']);
    if (userId.isEmpty) return;

    try {
      setState(() => _liking = true);

      final result = await _discoverService.likeUser(userId);

      if (!mounted) return;

      if (result['limitReached'] == true) {
        _showMessage('Daily like limit reached.');
        return;
      }

      setState(() {
        _users.removeWhere((item) => _text(item['id']) == userId);
      });

      if (result['matched'] == true) {
        _showMessage('It’s a match! You can now chat from Messages.');
      } else {
        _showMessage('Like sent. Chat unlocks only after a match.');
      }
    } catch (error, stackTrace) {
      debugPrint('YEZOR LIKE UI ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      _showMessage(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => _liking = false);
      }
    }
  }

  String _photo(Map<String, dynamic> user) {
    final photos = user['photos'];

    if (photos is Iterable && photos.isNotEmpty) {
      return photos.first.toString();
    }

    return _text(user['mainPhotoUrl'] ?? user['photoUrl']);
  }

  String _name(Map<String, dynamic> user) {
    if (_text(user['displayName']).isNotEmpty) {
      return _text(user['displayName']);
    }

    if (_text(user['firstName']).isNotEmpty) {
      return _text(user['firstName']);
    }

    return 'Yezor user';
  }

  String _meta(Map<String, dynamic> user) {
    final parts = [
      _text(user['gender']),
      _num(user['age']) > 0 ? '${_num(user['age'])} y.o.' : '',
      _text(user['city']),
    ].where((e) => e.isNotEmpty).toList();

    return parts.join(' · ');
  }

  String _text(dynamic value) => value?.toString().trim() ?? '';

  int _num(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YezorColors.background,
      appBar: AppBar(
        title: const Text('Kinksters'),
        actions: [
          IconButton(
            onPressed: _loadKinksters,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Trending Kinksters', style: YezorText.pageTitle),
                const SizedBox(height: 6),
                const Text(
                  'Popular, active and verified profiles ranked by engagement.',
                  style: YezorText.muted,
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final category = _categories[index];
                      final selected = category == _selectedCategory;

                      return ChoiceChip(
                        selected: selected,
                        label: Text(category),
                        onSelected: (_) {
                          setState(() => _selectedCategory = category);
                          _loadKinksters();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: YezorColors.primary,
                    ),
                  )
                : _users.isEmpty
                ? _EmptyKinksters(onReload: _loadKinksters)
                : RefreshIndicator(
                    onRefresh: _loadKinksters,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                      itemCount: _users.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemBuilder: (context, index) {
                        final user = _users[index];

                        return _KinksterCard(
                          rank: index + 1,
                          photo: _photo(user),
                          name: _name(user),
                          meta: _meta(user),
                          score: user['popularityScore'] as int,
                          likes: user['likesReceived'] as int,
                          views: user['profileViews'] as int,
                          badges: List<String>.from(user['badges'] ?? []),
                          loading: _liking,
                          onLike: () => _likeUser(user),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _KinksterCard extends StatelessWidget {
  const _KinksterCard({
    required this.rank,
    required this.photo,
    required this.name,
    required this.meta,
    required this.score,
    required this.likes,
    required this.views,
    required this.badges,
    required this.loading,
    required this.onLike,
  });

  final int rank;
  final String photo;
  final String name;
  final String meta;
  final int score;
  final int likes;
  final int views;
  final List<String> badges;
  final bool loading;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: YezorColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: YezorColors.border),
        boxShadow: YezorShadows.soft,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(28),
            ),
            child: SizedBox(
              width: 122,
              height: 170,
              child: photo.isEmpty
                  ? Container(
                      color: YezorColors.surfaceElevated,
                      child: const Icon(
                        Icons.person_rounded,
                        color: YezorColors.primary,
                        size: 54,
                      ),
                    )
                  : Image.network(photo, fit: BoxFit.cover),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          gradient: YezorColors.primaryGradient,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '#$rank',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$score pts',
                        style: const TextStyle(
                          color: YezorColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(name, style: YezorText.sectionTitle),
                  const SizedBox(height: 4),
                  Text(meta, style: YezorText.muted),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: badges.map((badge) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: YezorColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge,
                          style: const TextStyle(
                            color: YezorColors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 11),
                  Row(
                    children: [
                      _MiniStat(icon: Icons.favorite_rounded, value: '$likes'),
                      const SizedBox(width: 10),
                      _MiniStat(
                        icon: Icons.visibility_rounded,
                        value: '$views',
                      ),
                      const Spacer(),
                      IconButton.filled(
                        onPressed: loading ? null : onLike,
                        icon: const Icon(Icons.favorite_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: YezorColors.textMuted, size: 15),
        const SizedBox(width: 4),
        Text(
          value,
          style: const TextStyle(
            color: YezorColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _EmptyKinksters extends StatelessWidget {
  const _EmptyKinksters({required this.onReload});

  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.local_fire_department_rounded,
              color: YezorColors.primary,
              size: 58,
            ),
            const SizedBox(height: 14),
            const Text('No Kinksters yet', style: YezorText.sectionTitle),
            const SizedBox(height: 8),
            const Text(
              'As users get likes, views and activity, trending profiles will appear here.',
              textAlign: TextAlign.center,
              style: YezorText.muted,
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: onReload,
              child: const Text('Refresh Kinksters'),
            ),
          ],
        ),
      ),
    );
  }
}
