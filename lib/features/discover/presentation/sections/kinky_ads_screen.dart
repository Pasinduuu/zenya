import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/zenya_theme.dart';

class KinkyAdsScreen extends StatefulWidget {
  const KinkyAdsScreen({super.key});

  @override
  State<KinkyAdsScreen> createState() => _KinkyAdsScreenState();
}

class _KinkyAdsScreenState extends State<KinkyAdsScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final TextEditingController _cityController = TextEditingController();

  String _selectedCategory = 'All';
  String _selectedCountry = 'Any';

  String get _uid => _auth.currentUser?.uid ?? '';

  static const List<String> _categories = [
    'All',
    'Dating',
    'Friendship',
    'Events',
    'Roleplay',
    'Couples',
    'Travel',
    'Photography',
    'Community',
  ];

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
  void dispose() {
    _cityController.dispose();
    super.dispose();
  }

  Query<Map<String, dynamic>> _adsQuery() {
    return _db.collection('kinkyAds').limit(80);
  }

  bool _passesLocalFilter(Map<String, dynamic> ad) {
    if (_selectedCategory != 'All' && ad['category'] != _selectedCategory) {
      return false;
    }

    if (_selectedCountry != 'Any' && ad['country'] != _selectedCountry) {
      return false;
    }

    final city = _cityController.text.trim().toLowerCase();

    if (city.isNotEmpty &&
        !(ad['city']?.toString().toLowerCase() ?? '').contains(city)) {
      return false;
    }

    final expiresAt = ad['expiresAt'];

    if (expiresAt is Timestamp && expiresAt.toDate().isBefore(DateTime.now())) {
      return false;
    }

    return true;
  }

  Future<void> _openCreateAdSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CreateAdSheet(),
    );

    if (created == true && mounted) {
      _showMessage('Ad created.');
    }
  }

  Future<void> _toggleInterest(String adId, Map<String, dynamic> ad) async {
    if (_uid.isEmpty) return;

    if (ad['userId'] == _uid) {
      _showMessage('This is your own ad.');
      return;
    }

    final interestRef = _db
        .collection('kinkyAds')
        .doc(adId)
        .collection('interestedUsers')
        .doc(_uid);

    final snapshot = await interestRef.get();

    if (snapshot.exists) {
      await interestRef.delete();

      await _db.collection('kinkyAds').doc(adId).set({
        'interestCount': FieldValue.increment(-1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _showMessage('Interest removed.');
      return;
    }

    await interestRef.set({
      'userId': _uid,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await _db.collection('kinkyAds').doc(adId).set({
      'interestCount': FieldValue.increment(1),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _showMessage('Interest sent. Chat unlocks only after you match.');
  }

  Future<void> _openComments(String adId, Map<String, dynamic> ad) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AdCommentsSheet(
        adId: adId,
        adTitle: ad['title']?.toString() ?? 'Ad',
      ),
    );
  }

  Future<void> _deleteAd(String adId) async {
    await _db.collection('kinkyAds').doc(adId).set({
      'status': 'deleted',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _showMessage('Ad removed.');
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
      backgroundColor: ZenyaColors.background,
      appBar: AppBar(
        title: const Text('Kinky Ads'),
        actions: [
          IconButton(
            onPressed: _openCreateAdSheet,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateAdSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Create Ad'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Community Ads', style: ZenyaText.pageTitle),
                const SizedBox(height: 6),
                const Text(
                  'Post and explore community ads. Interest is private and messaging only unlocks after a match.',
                  style: ZenyaText.muted,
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
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                  onSubmitted: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final category = _categories[index];

                      return ChoiceChip(
                        selected: category == _selectedCategory,
                        label: Text(category),
                        onSelected: (_) {
                          setState(() => _selectedCategory = category);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _adsQuery().snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const _AdsMessage(
                    icon: Icons.error_outline_rounded,
                    title: 'Could not load ads',
                    subtitle: 'Please try again later.',
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: ZenyaColors.primary,
                    ),
                  );
                }

                final ads = snapshot.data!.docs
                    .map((doc) => {'id': doc.id, ...doc.data()})
                    .where((ad) => ad['status'] == 'active')
                    .where(_passesLocalFilter)
                    .toList();

                ads.sort((a, b) {
                  final aTime = a['createdAt'];
                  final bTime = b['createdAt'];

                  if (aTime is Timestamp && bTime is Timestamp) {
                    return bTime.compareTo(aTime);
                  }

                  return 0;
                });

                if (ads.isEmpty) {
                  return _AdsMessage(
                    icon: Icons.campaign_rounded,
                    title: 'No ads yet',
                    subtitle: 'Create the first ad or adjust your filters.',
                    action: FilledButton(
                      onPressed: _openCreateAdSheet,
                      child: const Text('Create Ad'),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 96),
                  itemCount: ads.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final ad = ads[index];

                    return _AdCard(
                      ad: ad,
                      isMine: ad['userId'] == _uid,
                      onInterested: () => _toggleInterest(ad['id'], ad),
                      onComment: () => _openComments(ad['id'], ad),
                      onDelete: () => _deleteAd(ad['id']),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AdCard extends StatelessWidget {
  const _AdCard({
    required this.ad,
    required this.isMine,
    required this.onInterested,
    required this.onComment,
    required this.onDelete,
  });

  final Map<String, dynamic> ad;
  final bool isMine;
  final VoidCallback onInterested;
  final VoidCallback onComment;
  final VoidCallback onDelete;

  String _text(dynamic value) => value?.toString().trim() ?? '';

  @override
  Widget build(BuildContext context) {
    final interestCount = (ad['interestCount'] as num?)?.toInt() ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ZenyaColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: ZenyaColors.border),
        boxShadow: ZenyaShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_text(ad['imageUrl']).isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 1.6,
                child: Image.network(_text(ad['imageUrl']), fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              _Pill(
                label: _text(ad['category']).isEmpty
                    ? 'Ad'
                    : _text(ad['category']),
              ),
              const SizedBox(width: 8),
              _Pill(
                label: _text(ad['city']).isEmpty
                    ? _text(ad['country'])
                    : _text(ad['city']),
              ),
              const Spacer(),
              if (isMine)
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(_text(ad['title']), style: ZenyaText.sectionTitle),
          const SizedBox(height: 8),
          Text(_text(ad['description']), style: ZenyaText.muted),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(
                Icons.favorite_rounded,
                color: ZenyaColors.primary,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$interestCount interested · ${(ad['commentCount'] as num?)?.toInt() ?? 0} comments',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ZenyaColors.textMuted,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onComment,
                  icon: const Icon(Icons.mode_comment_outlined),
                  label: const Text('Comment'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: isMine ? null : onInterested,
                  icon: const Icon(Icons.favorite_rounded),
                  label: Text(isMine ? 'Your ad' : 'Interested'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Messaging is only available after both users match.',
            style: TextStyle(
              color: ZenyaColors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ZenyaColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: ZenyaColors.primary,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _AdCommentsSheet extends StatefulWidget {
  const _AdCommentsSheet({required this.adId, required this.adTitle});

  final String adId;
  final String adTitle;

  @override
  State<_AdCommentsSheet> createState() => _AdCommentsSheetState();
}

class _AdCommentsSheetState extends State<_AdCommentsSheet> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final TextEditingController _commentController = TextEditingController();

  bool _sending = false;

  String get _uid => _auth.currentUser?.uid ?? '';

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _sendComment() async {
    final text = _commentController.text.trim();

    if (text.length < 2 || _sending || _uid.isEmpty) return;

    setState(() => _sending = true);

    try {
      await _db
          .collection('kinkyAds')
          .doc(widget.adId)
          .collection('comments')
          .add({
            'userId': _uid,
            'text': text,
            'createdAt': FieldValue.serverTimestamp(),
          });

      await _db.collection('kinkyAds').doc(widget.adId).set({
        'commentCount': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _commentController.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (context, controller) {
        return Container(
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.viewInsetsOf(context).bottom + 14,
          ),
          decoration: const BoxDecoration(
            color: ZenyaColors.background,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: Column(
            children: [
              Container(
                width: 46,
                height: 5,
                decoration: BoxDecoration(
                  color: ZenyaColors.borderStrong,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.adTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ZenyaText.sectionTitle,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _db
                      .collection('kinkyAds')
                      .doc(widget.adId)
                      .collection('comments')
                      .orderBy('createdAt', descending: true)
                      .limit(80)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: ZenyaColors.primary,
                        ),
                      );
                    }

                    final comments = snapshot.data!.docs;

                    if (comments.isEmpty) {
                      return const Center(
                        child: Text(
                          'No comments yet. Be the first to comment.',
                          style: ZenyaText.muted,
                          textAlign: TextAlign.center,
                        ),
                      );
                    }

                    return ListView.separated(
                      controller: controller,
                      reverse: false,
                      itemCount: comments.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final comment = comments[index].data();

                        return Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: ZenyaColors.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: ZenyaColors.border),
                          ),
                          child: Text(
                            comment['text']?.toString() ?? '',
                            style: const TextStyle(
                              color: ZenyaColors.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Write a comment...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendComment,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CreateAdSheet extends StatefulWidget {
  const _CreateAdSheet();

  @override
  State<_CreateAdSheet> createState() => _CreateAdSheetState();
}

class _CreateAdSheetState extends State<_CreateAdSheet> {
  final ImagePicker _picker = ImagePicker();

  final FirebaseStorage _storage = FirebaseStorage.instance;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();

  bool _saving = false;

  File? _adImage;

  String _category = 'Dating';
  String _country = 'Australia';
  int _expiryDays = 14;

  String get _uid => _auth.currentUser?.uid ?? '';

  static const List<String> _categories = [
    'Dating',
    'Friendship',
    'Events',
    'Roleplay',
    'Couples',
    'Travel',
    'Photography',
    'Community',
  ];

  static const List<String> _countries = [
    'Australia',
    'Sri Lanka',
    'United States',
    'United Kingdom',
    'Canada',
    'India',
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _pickAdImage() async {
    final image = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1600,
      maxHeight: 1600,
    );

    if (image == null) return;

    setState(() {
      _adImage = File(image.path);
    });
  }

  Future<void> _createAd() async {
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final city = _cityController.text.trim();

    if (title.length < 5) {
      _showSheetMessage('Title must be at least 5 characters.');
      return;
    }

    if (description.length < 10) {
      _showSheetMessage('Description must be at least 10 characters.');
      return;
    }

    if (city.isEmpty) {
      _showSheetMessage('City is required.');
      return;
    }

    setState(() => _saving = true);

    try {
      debugPrint('KINKY AD CREATE: uid=$_uid');
      debugPrint('KINKY AD CREATE: title=$title');
      debugPrint('KINKY AD CREATE: city=$city');

      String imageUrl = '';

      if (_adImage != null) {
        final imageId = DateTime.now().millisecondsSinceEpoch.toString();

        final ref = _storage.ref('kinkyAds/$_uid/ad_$imageId.jpg');

        await ref.putFile(
          _adImage!,
          SettableMetadata(contentType: 'image/jpeg'),
        );

        imageUrl = await ref.getDownloadURL();
      }

      await _db.collection('kinkyAds').add({
        'userId': _uid,
        'title': title,
        'description': description,
        'category': _category,
        'country': _country,
        'city': city,
        'imageUrl': imageUrl,
        'hasImage': imageUrl.isNotEmpty,
        'status': 'active',
        'interestCount': 0,
        'commentCount': 0,
        'reportCount': 0,
        'expiresAt': Timestamp.fromDate(
          DateTime.now().add(Duration(days: _expiryDays)),
        ),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error, stackTrace) {
      debugPrint('KINKY AD CREATE ERROR: $error');
      debugPrint('KINKY AD CREATE STACK: $stackTrace');

      if (!mounted) return;

      _showSheetMessage('Could not create ad: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showSheetMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (context, controller) {
        return Container(
          padding: EdgeInsets.fromLTRB(
            18,
            16,
            18,
            MediaQuery.viewInsetsOf(context).bottom + 18,
          ),
          decoration: const BoxDecoration(
            color: ZenyaColors.background,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: ListView(
            controller: controller,
            children: [
              Center(
                child: Container(
                  width: 46,
                  height: 5,
                  decoration: BoxDecoration(
                    color: ZenyaColors.borderStrong,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Create Kinky Ad', style: ZenyaText.pageTitle),
              const SizedBox(height: 8),
              const Text(
                'Post a clear, respectful community ad. Keep it safe and within Zenya rules.',
                style: ZenyaText.muted,
              ),
              const SizedBox(height: 22),
              GestureDetector(
                onTap: _pickAdImage,
                child: Container(
                  height: 150,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: ZenyaColors.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: ZenyaColors.border),
                    image: _adImage == null
                        ? null
                        : DecorationImage(
                            image: FileImage(_adImage!),
                            fit: BoxFit.cover,
                          ),
                  ),
                  child: _adImage == null
                      ? const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_photo_alternate_outlined,
                              color: ZenyaColors.primary,
                              size: 34,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Add image to your ad',
                              style: TextStyle(
                                color: ZenyaColors.primary,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        )
                      : Align(
                          alignment: Alignment.topRight,
                          child: Container(
                            margin: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              onPressed: () {
                                setState(() {
                                  _adImage = null;
                                });
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: _categories
                    .map(
                      (item) =>
                          DropdownMenuItem(value: item, child: Text(item)),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _category = value);
                },
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _country,
                decoration: const InputDecoration(labelText: 'Country'),
                items: _countries
                    .map(
                      (item) =>
                          DropdownMenuItem(value: item, child: Text(item)),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _country = value);
                },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _cityController,
                decoration: const InputDecoration(
                  labelText: 'City',
                  prefixIcon: Icon(Icons.location_city_rounded),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'Example: Looking for event partner',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _descriptionController,
                minLines: 4,
                maxLines: 7,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'Explain what you are looking for clearly.',
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: _expiryDays,
                decoration: const InputDecoration(labelText: 'Ad expiry'),
                items: const [
                  DropdownMenuItem(value: 7, child: Text('7 days')),
                  DropdownMenuItem(value: 14, child: Text('14 days')),
                  DropdownMenuItem(value: 30, child: Text('30 days')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _expiryDays = value);
                },
              ),
              const SizedBox(height: 22),
              SizedBox(
                height: 54,
                child: FilledButton(
                  onPressed: _saving ? null : _createAd,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Post Ad'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AdsMessage extends StatelessWidget {
  const _AdsMessage({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: ZenyaColors.primary, size: 58),
            const SizedBox(height: 14),
            Text(title, style: ZenyaText.sectionTitle),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center, style: ZenyaText.muted),
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}
