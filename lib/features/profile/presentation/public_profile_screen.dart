import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/yezor_theme.dart';

class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({
    super.key,
    required this.userId,
    this.initialProfile,
  });

  final String userId;
  final Map<String, dynamic>? initialProfile;

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  late Future<Map<String, dynamic>?> _profileFuture;
  int _photoIndex = 0;

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadProfile();
  }

  Future<Map<String, dynamic>?> _loadProfile() async {
    if (widget.userId.trim().isEmpty) {
      return widget.initialProfile;
    }

    try {
      final snapshot = await _db.collection('users').doc(widget.userId).get();

      if (!snapshot.exists) {
        return widget.initialProfile;
      }

      return <String, dynamic>{'id': snapshot.id, ...?snapshot.data()};
    } catch (error) {
      debugPrint('PUBLIC PROFILE LOAD ERROR: $error');
      return widget.initialProfile;
    }
  }

  void _reload() {
    setState(() {
      _photoIndex = 0;
      _profileFuture = _loadProfile();
    });
  }

  String _text(dynamic value) => value?.toString().trim() ?? '';

  String _firstText(List<dynamic> values) {
    for (final value in values) {
      final result = _text(value);

      if (result.isNotEmpty) {
        return result;
      }
    }

    return '';
  }

  String _displayValue(dynamic value) {
    if (value is Iterable) {
      final values = value
          .map((item) => _text(item))
          .where((item) => item.isNotEmpty)
          .toList();

      return values.join(', ');
    }

    return _text(value);
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }

    return <String, dynamic>{};
  }

  List<String> _photos(Map<String, dynamic> profile) {
    final result = <String>[];

    void add(dynamic value) {
      final url = _text(value);

      if (url.isNotEmpty && !result.contains(url)) {
        result.add(url);
      }
    }

    add(profile['mainPhotoUrl']);
    add(profile['photoUrl']);
    add(profile['profilePhotoUrl']);

    final rawPhotos = profile['photos'];

    if (rawPhotos is Iterable) {
      for (final photo in rawPhotos) {
        if (photo is String) {
          add(photo);
        } else if (photo is Map) {
          add(
            photo['photoUrl'] ??
                photo['url'] ??
                photo['downloadUrl'] ??
                photo['uri'],
          );
        }
      }
    }

    final rawPhotoUrls = profile['photoUrls'];

    if (rawPhotoUrls is Iterable) {
      for (final photo in rawPhotoUrls) {
        add(photo);
      }
    }

    return result;
  }

  bool _verified(Map<String, dynamic> profile) {
    return profile['verified'] == true ||
        profile['idVerificationCompleted'] == true ||
        _text(profile['verificationStatus']).toLowerCase() == 'approved';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YezorColors.background,
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              snapshot.data == null) {
            return const Center(
              child: CircularProgressIndicator(color: YezorColors.primary),
            );
          }

          final profile = snapshot.data;

          if (profile == null) {
            return _ProfileUnavailable(onRetry: _reload);
          }

          return _PublicProfileContent(
            profile: profile,
            photos: _photos(profile),
            photoIndex: _photoIndex,
            verified: _verified(profile),
            text: _text,
            firstText: _firstText,
            displayValue: _displayValue,
            asMap: _asMap,
            onPhotoChanged: (index) {
              setState(() => _photoIndex = index);
            },
          );
        },
      ),
    );
  }
}

class _PublicProfileContent extends StatelessWidget {
  const _PublicProfileContent({
    required this.profile,
    required this.photos,
    required this.photoIndex,
    required this.verified,
    required this.text,
    required this.firstText,
    required this.displayValue,
    required this.asMap,
    required this.onPhotoChanged,
  });

  final Map<String, dynamic> profile;
  final List<String> photos;
  final int photoIndex;
  final bool verified;

  final String Function(dynamic value) text;
  final String Function(List<dynamic> values) firstText;
  final String Function(dynamic value) displayValue;
  final Map<String, dynamic> Function(dynamic value) asMap;
  final ValueChanged<int> onPhotoChanged;

  @override
  Widget build(BuildContext context) {
    final personalDetails = asMap(profile['personalDetails']);

    final name = firstText([
      profile['displayName'],
      profile['fullName'],
      profile['firstName'],
      'Yezor user',
    ]);

    final age = firstText([profile['age'], personalDetails['age']]);

    final city = firstText([profile['city'], personalDetails['city']]);

    final country = firstText([profile['country'], personalDetails['country']]);

    final gender = firstText([profile['gender'], personalDetails['gender']]);

    final sexuality = firstText([
      profile['sexuality'],
      profile['orientation'],
      personalDetails['sexuality'],
    ]);

    final bio = firstText([
      profile['bio'],
      profile['about'],
      personalDetails['bio'],
    ]);

    final location = [
      city,
      country,
    ].where((item) => item.isNotEmpty).join(', ');

    final title = age.isEmpty ? name : '$name, $age';

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          stretch: true,
          expandedHeight: MediaQuery.sizeOf(context).height * 0.60,
          backgroundColor: YezorColors.background,
          surfaceTintColor: YezorColors.background,
          leading: Padding(
            padding: const EdgeInsets.all(7),
            child: _RoundIconButton(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: () => Navigator.pop(context),
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: _RoundIconButton(
                icon: Icons.more_horiz_rounded,
                onTap: () => _showProfileActions(context, name),
              ),
            ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: _ProfilePhotoGallery(
              photos: photos,
              name: name,
              initialIndex: photoIndex,
              onChanged: onPhotoChanged,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Container(
            decoration: const BoxDecoration(
              color: YezorColors.background,
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            ),
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          color: YezorColors.text,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          height: 1.05,
                        ),
                      ),
                    ),
                    if (verified)
                      Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          color: YezorColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 21,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (gender.isNotEmpty || sexuality.isNotEmpty)
                  Text(
                    [
                      gender,
                      sexuality,
                    ].where((item) => item.isNotEmpty).join(' · '),
                    style: const TextStyle(
                      color: YezorColors.textSecondary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        color: YezorColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          location,
                          style: const TextStyle(
                            color: YezorColors.textMuted,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (bio.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  const _SectionTitle('About'),
                  const SizedBox(height: 10),
                  Text(
                    bio,
                    style: const TextStyle(
                      color: YezorColors.textSecondary,
                      fontSize: 16,
                      height: 1.55,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                _ProfileInformation(
                  profile: profile,
                  displayValue: displayValue,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showProfileActions(BuildContext context, String name) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: YezorColors.surface,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.flag_outlined,
                    color: YezorColors.danger,
                  ),
                  title: Text(
                    'Report $name',
                    style: const TextStyle(
                      color: YezorColors.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onTap: () => Navigator.pop(context),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.block_rounded,
                    color: YezorColors.danger,
                  ),
                  title: Text(
                    'Block $name',
                    style: const TextStyle(
                      color: YezorColors.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProfilePhotoGallery extends StatefulWidget {
  const _ProfilePhotoGallery({
    required this.photos,
    required this.name,
    required this.initialIndex,
    required this.onChanged,
  });

  final List<String> photos;
  final String name;
  final int initialIndex;
  final ValueChanged<int> onChanged;

  @override
  State<_ProfilePhotoGallery> createState() => _ProfilePhotoGalleryState();
}

class _ProfilePhotoGalleryState extends State<_ProfilePhotoGallery> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();

    final safeInitialIndex = widget.photos.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.photos.length - 1);

    _index = safeInitialIndex;
    _controller = PageController(initialPage: safeInitialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.photos.isEmpty) {
      return Container(
        color: YezorColors.surfaceSoft,
        alignment: Alignment.center,
        child: Text(
          widget.name.isEmpty ? 'Z' : widget.name[0].toUpperCase(),
          style: const TextStyle(
            color: YezorColors.primary,
            fontSize: 100,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: widget.photos.length,
          onPageChanged: (index) {
            setState(() => _index = index);
            widget.onChanged(index);
          },
          itemBuilder: (context, index) {
            return InteractiveViewer(
              minScale: 1,
              maxScale: 3,
              child: Image.network(
                widget.photos[index],
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) {
                    return child;
                  }

                  return const Center(
                    child: CircularProgressIndicator(
                      color: YezorColors.primary,
                    ),
                  );
                },
                errorBuilder: (_, __, ___) {
                  return Container(
                    color: YezorColors.surfaceSoft,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.person_rounded,
                      color: YezorColors.primary,
                      size: 90,
                    ),
                  );
                },
              ),
            );
          },
        ),
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x55000000),
                    Colors.transparent,
                    Colors.transparent,
                    Color(0x44000000),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 10,
          left: 68,
          right: 68,
          child: Row(
            children: List.generate(
              widget.photos.length,
              (index) => Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: index == _index ? 4 : 3,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: index == _index
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileInformation extends StatelessWidget {
  const _ProfileInformation({
    required this.profile,
    required this.displayValue,
  });

  final Map<String, dynamic> profile;
  final String Function(dynamic value) displayValue;

  @override
  Widget build(BuildContext context) {
    final rows = <MapEntry<String, dynamic>>[
      MapEntry('Looking for', profile['lookingFor']),
      MapEntry('Desires', profile['desires']),
      MapEntry('Interests', profile['interests']),
      MapEntry('Roles', profile['roles']),
      MapEntry('Relationship', profile['relationshipStatus']),
      MapEntry('Languages', profile['languages']),
      MapEntry('Height', profile['height']),
      MapEntry('Education', profile['education']),
      MapEntry('Zodiac', profile['zodiac']),
    ];

    final visibleRows = rows.where((row) {
      return displayValue(row.value).isNotEmpty;
    }).toList();

    if (visibleRows.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 30),
        const _SectionTitle('Profile details'),
        const SizedBox(height: 14),
        ...visibleRows.map((row) {
          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: YezorColors.surfaceSoft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: YezorColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.key,
                  style: const TextStyle(
                    color: YezorColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  displayValue(row.value),
                  style: const TextStyle(
                    color: YezorColors.text,
                    fontSize: 15,
                    height: 1.4,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: YezorColors.text,
        fontSize: 21,
        fontWeight: FontWeight.w900,
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 21),
        ),
      ),
    );
  }
}

class _ProfileUnavailable extends StatelessWidget {
  const _ProfileUnavailable({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: YezorColors.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: YezorColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.person_off_outlined,
                  color: YezorColors.primary,
                  size: 62,
                ),
                const SizedBox(height: 18),
                const Text(
                  'Profile unavailable',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: YezorColors.text,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'We could not load this profile right now.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: YezorColors.textMuted,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
