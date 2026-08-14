import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/yezor_theme.dart';
import '../../services/discover_service.dart';

class SpanksScreen extends StatefulWidget {
  const SpanksScreen({super.key});

  @override
  State<SpanksScreen> createState() => _SpanksScreenState();
}

class _SpanksScreenState extends State<SpanksScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final DiscoverService _discoverService = DiscoverService.instance;

  final TextEditingController _cityController = TextEditingController();

  bool _loading = true;
  bool _liking = false;

  String _selectedCountry = 'Any';

  List<Map<String, dynamic>> _matches = [];

  String get _uid => _auth.currentUser?.uid ?? '';

  static const List<String> _countries = [
    'Any',
    'Australia',
    'Sri Lanka',
    'United States',
    'United Kingdom',
    'Canada',
    'India',
  ];

  @override
  void initState() {
    super.initState();
    _loadSparks();
  }

  @override
  void dispose() {
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _loadSparks() async {
    if (_uid.isEmpty) {
      setState(() => _loading = false);
      return;
    }

    try {
      setState(() => _loading = true);

      final meSnap = await _db.collection('users').doc(_uid).get();
      final me = {'id': meSnap.id, ...?meSnap.data()};

      final blockedIds = await _loadBlockedIds();
      final matchedIds = await _loadMatchedIds();

      final usersSnap = await _db.collection('users').limit(200).get();

      final scored = <Map<String, dynamic>>[];

      for (final doc in usersSnap.docs) {
        if (doc.id == _uid) continue;
        if (blockedIds.contains(doc.id)) continue;
        if (matchedIds.contains(doc.id)) continue;

        final user = {'id': doc.id, ...doc.data()};

        if (user['isHidden'] == true) continue;
        if (!_passesLocationFilter(user)) continue;

        final score = _compatibilityScore(me, user);

        if (score < 25) continue;

        scored.add({
          ...user,
          'compatibilityScore': score,
          'matchReasons': _matchReasons(me, user),
        });
      }

      scored.sort((a, b) {
        return (b['compatibilityScore'] as int).compareTo(
          a['compatibilityScore'] as int,
        );
      });

      if (!mounted) return;

      setState(() {
        _matches = scored.take(50).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not load Sparks.');
    }
  }

  bool _passesLocationFilter(Map<String, dynamic> user) {
    final selectedCountry = _selectedCountry.trim().toLowerCase();
    final selectedCity = _cityController.text.trim().toLowerCase();

    if (selectedCountry != 'any' &&
        selectedCountry.isNotEmpty &&
        _text(user['country']).toLowerCase() != selectedCountry) {
      return false;
    }

    if (selectedCity.isNotEmpty &&
        !_text(user['city']).toLowerCase().contains(selectedCity)) {
      return false;
    }

    return true;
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
        _matches.removeWhere((item) => _text(item['id']) == userId);
      });

      if (result['matched'] == true) {
        _showMessage('It’s a match! You can now chat from Messages.');
      } else {
        _showMessage('Like sent. You can chat only if they like you back.');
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

  int _compatibilityScore(Map<String, dynamic> me, Map<String, dynamic> user) {
    var score = 20;

    score += _sharedScore(me['lookingFor'], user['lookingFor'], 18);
    score += _sharedScore(me['desires'], user['desires'], 20);
    score += _sharedScore(me['interests'], user['interests'], 16);
    score += _sharedScore(
      me['bdsmRoles'] ?? me['roles'],
      user['bdsmRoles'] ?? user['roles'],
      12,
    );
    score += _sharedScore(
      me['sexuality'] ?? me['orientation'],
      user['sexuality'] ?? user['orientation'],
      8,
    );

    if (_text(me['city']).isNotEmpty &&
        _text(me['city']).toLowerCase() == _text(user['city']).toLowerCase()) {
      score += 8;
    }

    if (_text(me['country']).isNotEmpty &&
        _text(me['country']).toLowerCase() ==
            _text(user['country']).toLowerCase()) {
      score += 4;
    }

    final myAge = _num(me['age']);
    final theirAge = _num(user['age']);

    if (myAge > 0 && theirAge > 0) {
      final difference = (myAge - theirAge).abs();

      if (difference <= 3) {
        score += 8;
      } else if (difference <= 7) {
        score += 5;
      } else if (difference <= 12) {
        score += 2;
      }
    }

    if (user['verified'] == true || user['isVerified'] == true) {
      score += 5;
    }

    if (_profileCompletion(user) >= 70) {
      score += 4;
    }

    if (user['isOnline'] == true || user['online'] == true) {
      score += 3;
    }

    return score.clamp(0, 99);
  }

  int _sharedScore(dynamic a, dynamic b, int maxScore) {
    final first = _toSet(a);
    final second = _toSet(b);

    if (first.isEmpty || second.isEmpty) return 0;

    final shared = first.intersection(second).length;
    final total = max(first.length, second.length);

    return ((shared / total) * maxScore).round();
  }

  List<String> _matchReasons(
    Map<String, dynamic> me,
    Map<String, dynamic> user,
  ) {
    final reasons = <String>[];

    void addShared(String label, dynamic a, dynamic b) {
      final shared = _toSet(a).intersection(_toSet(b));
      if (shared.isNotEmpty) {
        reasons.add('$label: ${shared.take(3).join(', ')}');
      }
    }

    addShared('Same desires', me['desires'], user['desires']);
    addShared('Common interests', me['interests'], user['interests']);
    addShared(
      'Looking for similar things',
      me['lookingFor'],
      user['lookingFor'],
    );

    if (_text(me['city']).isNotEmpty &&
        _text(me['city']).toLowerCase() == _text(user['city']).toLowerCase()) {
      reasons.add('Same city');
    }

    if (user['verified'] == true || user['isVerified'] == true) {
      reasons.add('Verified profile');
    }

    if (reasons.isEmpty) {
      reasons.add('Strong overall profile match');
    }

    return reasons.take(4).toList();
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

  Set<String> _toSet(dynamic value) {
    if (value is Iterable) {
      return value
          .map((e) => e.toString().trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toSet();
    }

    if (value is String && value.trim().isNotEmpty) {
      return {value.trim().toLowerCase()};
    }

    return <String>{};
  }

  String _text(dynamic value) => value?.toString().trim() ?? '';

  int _num(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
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
      appBar: AppBar(title: const Text('Sparks')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Your Best Matches', style: YezorText.pageTitle),
                const SizedBox(height: 6),
                const Text(
                  'People ranked by compatibility. Like them first — chat opens only when you both match.',
                  style: YezorText.muted,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCountry,
                  decoration: const InputDecoration(
                    labelText: 'Country',
                    prefixIcon: Icon(Icons.public_rounded),
                  ),
                  items: _countries
                      .map(
                        (country) => DropdownMenuItem(
                          value: country,
                          child: Text(country),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _selectedCountry = value);
                    _loadSparks();
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _cityController,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: 'City',
                    prefixIcon: const Icon(Icons.location_city_rounded),
                    suffixIcon: IconButton(
                      onPressed: () {
                        _cityController.clear();
                        _loadSparks();
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                  onSubmitted: (_) => _loadSparks(),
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
                : _matches.isEmpty
                ? _EmptySparks(onReload: _loadSparks)
                : RefreshIndicator(
                    onRefresh: _loadSparks,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                      itemCount: _matches.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemBuilder: (context, index) {
                        final user = _matches[index];

                        return _SparkCard(
                          user: user,
                          photo: _photo(user),
                          name: _name(user),
                          meta: _meta(user),
                          score: user['compatibilityScore'] as int,
                          reasons: List<String>.from(
                            user['matchReasons'] ?? [],
                          ),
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

class _SparkCard extends StatelessWidget {
  const _SparkCard({
    required this.user,
    required this.photo,
    required this.name,
    required this.meta,
    required this.score,
    required this.reasons,
    required this.loading,
    required this.onLike,
  });

  final Map<String, dynamic> user;
  final String photo;
  final String name;
  final String meta;
  final int score;
  final List<String> reasons;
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 1.35,
                  child: photo.isEmpty
                      ? Container(
                          color: YezorColors.surfaceElevated,
                          child: const Icon(
                            Icons.person_rounded,
                            color: YezorColors.primary,
                            size: 62,
                          ),
                        )
                      : Image.network(photo, fit: BoxFit.cover),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: YezorColors.primaryGradient,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$score% Match',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: YezorText.sectionTitle),
                const SizedBox(height: 4),
                Text(meta, style: YezorText.muted),
                const SizedBox(height: 13),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: reasons.map((reason) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: YezorColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        reason,
                        style: const TextStyle(
                          color: YezorColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: loading ? null : onLike,
                    icon: const Icon(Icons.favorite_rounded),
                    label: const Text('Like'),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Messaging unlocks only after both users match.',
                  style: TextStyle(
                    color: YezorColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptySparks extends StatelessWidget {
  const _EmptySparks({required this.onReload});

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
              Icons.auto_awesome_rounded,
              color: YezorColors.primary,
              size: 58,
            ),
            const SizedBox(height: 14),
            const Text('No Sparks yet', style: YezorText.sectionTitle),
            const SizedBox(height: 8),
            const Text(
              'Try changing the country or city filter, or complete your profile to improve your best matches.',
              textAlign: TextAlign.center,
              style: YezorText.muted,
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: onReload,
              child: const Text('Refresh Sparks'),
            ),
          ],
        ),
      ),
    );
  }
}
