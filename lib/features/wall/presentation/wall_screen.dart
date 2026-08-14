import '../../../app/yezor_router.dart';
import '../../notifications/data/notification_repository.dart';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/yezor_theme.dart';
import '../../profile/presentation/public_profile_screen.dart';

class WallScreen extends StatefulWidget {
  const WallScreen({super.key});

  @override
  State<WallScreen> createState() => _WallScreenState();
}

class _WallScreenState extends State<WallScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _picker = ImagePicker();

  final TextEditingController _postController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  Map<String, dynamic>? _myProfile;
  File? _selectedImage;

  bool _posting = false;
  String _searchQuery = '';

  String get _uid => _auth.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _loadMyProfile();
  }

  @override
  void dispose() {
    _postController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMyProfile() async {
    if (_uid.isEmpty) return;

    try {
      final snapshot = await _db.collection('users').doc(_uid).get();

      if (!mounted || !snapshot.exists) return;

      setState(() {
        _myProfile = <String, dynamic>{'id': snapshot.id, ...?snapshot.data()};
      });
    } catch (error) {
      debugPrint('WALL PROFILE ERROR: $error');
    }
  }

  String _text(dynamic value) => value?.toString().trim() ?? '';

  String _name(Map<String, dynamic>? user) {
    if (user == null) return 'Yezor user';

    for (final value in [
      user['displayName'],
      user['fullName'],
      user['firstName'],
    ]) {
      final result = _text(value);
      if (result.isNotEmpty) return result;
    }

    return 'Yezor user';
  }

  String _photo(Map<String, dynamic>? user) {
    if (user == null) return '';

    for (final value in [
      user['mainPhotoUrl'],
      user['photoUrl'],
      user['profilePhotoUrl'],
    ]) {
      final result = _text(value);
      if (result.isNotEmpty) return result;
    }

    final photos = user['photos'];

    if (photos is Iterable && photos.isNotEmpty) {
      final first = photos.first;

      if (first is String) return first;

      if (first is Map) {
        return _text(
          first['photoUrl'] ??
              first['url'] ??
              first['downloadUrl'] ??
              first['uri'],
        );
      }
    }

    return '';
  }

  String _initial(Map<String, dynamic>? user) {
    final name = _name(user);
    return name.isEmpty ? 'Z' : name[0].toUpperCase();
  }

  bool _verified(Map<String, dynamic>? user) {
    return user?['verified'] == true ||
        user?['isVerified'] == true ||
        user?['idVerificationCompleted'] == true ||
        _text(user?['verificationStatus']).toLowerCase() == 'approved';
  }

  String _timeAgo(dynamic value) {
    DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value;
    }

    if (date == null) return 'Just now';

    final difference = DateTime.now().difference(date);

    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m';
    if (difference.inHours < 24) return '${difference.inHours}h';
    if (difference.inDays < 7) return '${difference.inDays}d';

    return '${(difference.inDays / 7).floor()}w';
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: YezorColors.text,
          content: Text(
            message,
            style: const TextStyle(
              color: YezorColors.background,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
  }

  Future<void> _openProfile(String userId) async {
    if (userId.isEmpty) return;

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PublicProfileScreen(userId: userId)),
    );
  }

  Future<void> _pickImage({required StateSetter setModalState}) async {
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
      );

      if (image == null || !mounted) return;

      setState(() {
        _selectedImage = File(image.path);
      });

      setModalState(() {});
    } catch (error) {
      _message('Unable to open your photo library.');
    }
  }

  Future<String> _uploadImage({
    required String postId,
    required File file,
  }) async {
    final extension = file.path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';

    final reference = _storage.ref(
      'wallPosts/$_uid/$postId/post_image.$extension',
    );

    await reference.putFile(file);

    return reference.getDownloadURL();
  }

  Future<void> _createPost() async {
    final caption = _postController.text.trim();

    if (_uid.isEmpty) {
      _message('Please sign in again.');
      return;
    }

    if (caption.isEmpty && _selectedImage == null) {
      _message('Write something or add a photo.');
      return;
    }

    if (_selectedImage != null && caption.isEmpty) {
      _message('Please add a caption for your photo.');
      return;
    }

    setState(() => _posting = true);

    try {
      final postReference = _db.collection('wallPosts').doc();

      var imageUrl = '';

      if (_selectedImage != null) {
        imageUrl = await _uploadImage(
          postId: postReference.id,
          file: _selectedImage!,
        );
      }

      await postReference.set(<String, dynamic>{
        'postId': postReference.id,
        'userId': _uid,
        'authorId': _uid,
        'authorDisplayName': _name(_myProfile),
        'authorPhotoUrl': _photo(_myProfile),
        'content': caption,
        'caption': caption,
        'imageUrl': imageUrl,
        'images': imageUrl.isEmpty ? <String>[] : <String>[imageUrl],
        'type': imageUrl.isEmpty ? 'text' : 'photo',
        'postType': imageUrl.isEmpty ? 'text' : 'image',
        'likeCount': 0,
        'commentCount': 0,
        'shareCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      _postController.clear();

      if (!mounted) return;

      setState(() {
        _selectedImage = null;
      });

      Navigator.of(context).pop();
      _message('Your post is live.');
    } catch (error, stackTrace) {
      debugPrint('WALL CREATE ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      _message('Unable to publish the post.');
    } finally {
      if (mounted) {
        setState(() => _posting = false);
      }
    }
  }

  void _openComposer({bool pickPhoto = false}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AnimatedPadding(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Container(
                decoration: const BoxDecoration(
                  color: YezorColors.background,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: YezorColors.border,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _selectedImage == null
                                    ? 'Create post'
                                    : 'Create photo post',
                                style: const TextStyle(
                                  color: YezorColors.text,
                                  fontSize: 23,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _postController,
                          autofocus: !pickPhoto,
                          minLines: 3,
                          maxLines: 7,
                          style: const TextStyle(
                            color: YezorColors.text,
                            fontSize: 16,
                          ),
                          decoration: InputDecoration(
                            hintText: 'What’s on your mind?',
                            hintStyle: const TextStyle(
                              color: YezorColors.textMuted,
                            ),
                            filled: true,
                            fillColor: YezorColors.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: const BorderSide(
                                color: YezorColors.border,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: const BorderSide(
                                color: YezorColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: const BorderSide(
                                color: YezorColors.primary,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (_selectedImage != null)
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(22),
                                child: Image.file(
                                  _selectedImage!,
                                  width: double.infinity,
                                  height: 280,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Material(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  shape: const CircleBorder(),
                                  child: IconButton(
                                    onPressed: () {
                                      setState(() => _selectedImage = null);
                                      setModalState(() {});
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: () =>
                                _pickImage(setModalState: setModalState),
                            icon: const Icon(Icons.add_photo_alternate_rounded),
                            label: const Text('Add photo'),
                          ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: FilledButton(
                            onPressed: _posting ? null : _createPost,
                            child: _posting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Post',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      if (!_posting && mounted) {
        setState(() => _selectedImage = null);
        _postController.clear();
      }
    });

    if (pickPhoto) {
      Future<void>.delayed(const Duration(milliseconds: 250), () async {
        if (!mounted) return;

        final image = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 82,
        );

        if (image == null || !mounted) return;

        setState(() => _selectedImage = File(image.path));
      });
    }
  }

  void _openSearch() {
    _searchController.text = _searchQuery;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: YezorColors.background,
      builder: (context) {
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Search wall',
                        style: TextStyle(
                          color: YezorColors.text,
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(color: YezorColors.text),
                  decoration: InputDecoration(
                    hintText: 'Search by username or post text',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                  onChanged: (value) {
                    setState(() {
                      _searchQuery = value.trim().toLowerCase();
                    });
                  },
                  onSubmitted: (_) => Navigator.pop(context),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _matchesSearch(Map<String, dynamic> post) {
    if (_searchQuery.isEmpty) return true;

    final text = [
      post['authorDisplayName'],
      post['caption'],
      post['content'],
      post['sharedByDisplayName'],
      post['originalAuthorDisplayName'],
    ].map(_text).join(' ').toLowerCase();

    return text.contains(_searchQuery);
  }

  @override
  Widget build(BuildContext context) {
    final feed = _db
        .collection('wallPosts')
        .orderBy('createdAt', descending: true)
        .snapshots();

    return Scaffold(
      backgroundColor: YezorColors.background,
      floatingActionButton: FloatingActionButton(
        heroTag: 'wall_create_post',
        backgroundColor: YezorColors.primary,
        foregroundColor: Colors.white,
        onPressed: _openComposer,
        child: const Icon(Icons.add_rounded, size: 31),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _WallHeader(
              onSearch: _openSearch,
              onNotifications: () {
                Navigator.of(context).pushNamed(YezorRoutes.notifications);
              },
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: feed,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text(
                        'Unable to load the wall.',
                        style: TextStyle(color: YezorColors.text),
                      ),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: YezorColors.primary,
                      ),
                    );
                  }

                  final posts = snapshot.data!.docs
                      .map(
                        (document) => <String, dynamic>{
                          'id': document.id,
                          ...document.data(),
                        },
                      )
                      .where(_matchesSearch)
                      .toList();

                  return ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 116),
                    itemCount: posts.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Column(
                          children: [
                            _CreatePostCard(
                              photoUrl: _photo(_myProfile),
                              initial: _initial(_myProfile),
                              onTap: _openComposer,
                            ),
                            const SizedBox(height: 12),
                            _QuickActions(
                              onPhoto: () => _openComposer(pickPhoto: true),
                              onThread: _openComposer,
                            ),
                            if (_searchQuery.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Results for “$_searchQuery”',
                                      style: const TextStyle(
                                        color: YezorColors.textMuted,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      setState(() => _searchQuery = '');
                                    },
                                    child: const Text('Clear'),
                                  ),
                                ],
                              ),
                            ],
                            if (posts.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 70),
                                child: Text(
                                  'No posts found.',
                                  style: TextStyle(
                                    color: YezorColors.textMuted,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        );
                      }

                      final post = posts[index - 1];

                      return _SocialPostCard(
                        key: ValueKey(post['id']),
                        post: post,
                        currentUserId: _uid,
                        currentUserProfile: _myProfile,
                        db: _db,
                        name: _name,
                        photo: _photo,
                        initial: _initial,
                        verified: _verified,
                        timeAgo: _timeAgo,
                        onMessage: _message,
                        onOpenProfile: _openProfile,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SocialPostCard extends StatefulWidget {
  const _SocialPostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    required this.currentUserProfile,
    required this.db,
    required this.name,
    required this.photo,
    required this.initial,
    required this.verified,
    required this.timeAgo,
    required this.onMessage,
    required this.onOpenProfile,
  });

  final Map<String, dynamic> post;
  final String currentUserId;
  final Map<String, dynamic>? currentUserProfile;
  final FirebaseFirestore db;

  final String Function(Map<String, dynamic>? user) name;
  final String Function(Map<String, dynamic>? user) photo;
  final String Function(Map<String, dynamic>? user) initial;
  final bool Function(Map<String, dynamic>? user) verified;
  final String Function(dynamic value) timeAgo;

  final ValueChanged<String> onMessage;
  final ValueChanged<String> onOpenProfile;

  @override
  State<_SocialPostCard> createState() => _SocialPostCardState();
}

class _SocialPostCardState extends State<_SocialPostCard> {
  bool _likeBusy = false;
  bool _shareBusy = false;

  String get _postId => widget.post['id'].toString();

  String get _authorId =>
      (widget.post['userId'] ?? widget.post['authorId'] ?? '').toString();

  Future<Map<String, dynamic>> _loadAuthor() async {
    if (_authorId.isEmpty) return <String, dynamic>{};

    final snapshot = await widget.db.collection('users').doc(_authorId).get();

    return <String, dynamic>{'id': snapshot.id, ...?snapshot.data()};
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> get _likesStream => widget.db
      .collection('wallPosts')
      .doc(_postId)
      .collection('likes')
      .snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> get _commentsStream => widget.db
      .collection('wallPosts')
      .doc(_postId)
      .collection('comments')
      .orderBy('createdAt')
      .snapshots();

  Future<void> _toggleLike() async {
    if (_likeBusy || widget.currentUserId.isEmpty) return;

    setState(() => _likeBusy = true);

    final postReference = widget.db.collection('wallPosts').doc(_postId);

    final likeReference = postReference
        .collection('likes')
        .doc(widget.currentUserId);

    try {
      await widget.db.runTransaction((transaction) async {
        final likeSnapshot = await transaction.get(likeReference);
        final postSnapshot = await transaction.get(postReference);

        if (!postSnapshot.exists) {
          throw StateError('This post no longer exists.');
        }

        final currentCount =
            (postSnapshot.data()?['likeCount'] as num?)?.toInt() ?? 0;

        if (likeSnapshot.exists) {
          transaction.delete(likeReference);

          transaction.update(postReference, <String, dynamic>{
            'likeCount': currentCount > 0 ? currentCount - 1 : 0,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          transaction.set(likeReference, <String, dynamic>{
            'userId': widget.currentUserId,
            'postId': _postId,
            'createdAt': FieldValue.serverTimestamp(),
          });

          transaction.update(postReference, <String, dynamic>{
            'likeCount': currentCount + 1,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (error, stackTrace) {
      debugPrint('WALL LIKE ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      widget.onMessage('Unable to update the like.');
    } finally {
      if (mounted) {
        setState(() => _likeBusy = false);
      }
    }
  }

  Future<void> _sharePost() async {
    if (_shareBusy || widget.currentUserId.isEmpty) return;

    setState(() => _shareBusy = true);

    try {
      final reference = widget.db.collection('wallPosts').doc();

      final originalCaption =
          (widget.post['caption'] ?? widget.post['content'] ?? '').toString();

      final originalImage = widget.post['imageUrl']?.toString() ?? '';

      await reference.set(<String, dynamic>{
        'postId': reference.id,
        'userId': widget.currentUserId,
        'authorId': widget.currentUserId,
        'authorDisplayName': widget.name(widget.currentUserProfile),
        'authorPhotoUrl': widget.photo(widget.currentUserProfile),
        'type': 'share',
        'postType': 'share',
        'sharedPostId': _postId,
        'originalPostId': _postId,
        'originalAuthorId': _authorId,
        'originalAuthorDisplayName':
            widget.post['authorDisplayName']?.toString() ?? 'Yezor user',
        'originalAuthorPhotoUrl':
            widget.post['authorPhotoUrl']?.toString() ?? '',
        'originalCaption': originalCaption,
        'originalImageUrl': originalImage,
        'caption': '',
        'content': '',
        'imageUrl': '',
        'images': <String>[],
        'likeCount': 0,
        'commentCount': 0,
        'shareCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await widget.db.collection('wallPosts').doc(_postId).update({
        'shareCount': FieldValue.increment(1),
      });

      widget.onMessage('Post shared to the wall.');
    } catch (error, stackTrace) {
      debugPrint('WALL SHARE ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      widget.onMessage('Unable to share the post.');
    } finally {
      if (mounted) {
        setState(() => _shareBusy = false);
      }
    }
  }

  Future<void> _deletePost() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete post?'),
          content: const Text(
            'This will permanently remove the post, likes and comments.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      final postReference = widget.db.collection('wallPosts').doc(_postId);

      final likes = await postReference.collection('likes').get();
      final comments = await postReference.collection('comments').get();

      var batch = widget.db.batch();
      var operations = 0;

      for (final document in [...likes.docs, ...comments.docs]) {
        batch.delete(document.reference);
        operations++;

        if (operations >= 400) {
          await batch.commit();
          batch = widget.db.batch();
          operations = 0;
        }
      }

      batch.delete(postReference);
      await batch.commit();

      widget.onMessage('Post deleted.');
    } catch (error, stackTrace) {
      debugPrint('WALL DELETE ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      widget.onMessage('Unable to delete the post.');
    }
  }

  void _openComments() {
    final controller = TextEditingController();
    var sending = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> sendComment() async {
              final text = controller.text.trim();

              if (text.isEmpty || sending) return;

              setModalState(() => sending = true);

              try {
                final commentReference = widget.db
                    .collection('wallPosts')
                    .doc(_postId)
                    .collection('comments')
                    .doc();

                await commentReference.set(<String, dynamic>{
                  'commentId': commentReference.id,
                  'postId': _postId,
                  'userId': widget.currentUserId,
                  'authorId': widget.currentUserId,
                  'authorDisplayName': widget.name(widget.currentUserProfile),
                  'authorPhotoUrl': widget.photo(widget.currentUserProfile),
                  'text': text,
                  'createdAt': FieldValue.serverTimestamp(),
                });

                await widget.db.collection('wallPosts').doc(_postId).update({
                  'commentCount': FieldValue.increment(1),
                });

                controller.clear();
              } catch (error) {
                widget.onMessage('Unable to post your comment.');
              } finally {
                setModalState(() => sending = false);
              }
            }

            return AnimatedPadding(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: FractionallySizedBox(
                heightFactor: 0.84,
                child: Container(
                  decoration: const BoxDecoration(
                    color: YezorColors.background,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(30),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      children: [
                        Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: YezorColors.border,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Comments',
                                style: TextStyle(
                                  color: YezorColors.text,
                                  fontSize: 23,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                        Expanded(
                          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                            stream: _commentsStream,
                            builder: (context, snapshot) {
                              final comments = snapshot.data?.docs ?? [];

                              if (comments.isEmpty) {
                                return const Center(
                                  child: Text(
                                    'No comments yet.\nStart the conversation.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: YezorColors.textMuted,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                );
                              }

                              return ListView.builder(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                itemCount: comments.length,
                                itemBuilder: (context, index) {
                                  final comment = comments[index].data();

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _WallAvatar(
                                          url:
                                              comment['authorPhotoUrl']
                                                  ?.toString() ??
                                              '',
                                          initial:
                                              (comment['authorDisplayName']
                                                          ?.toString() ??
                                                      'Z')[0]
                                                  .toUpperCase(),
                                          size: 38,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: YezorColors.surfaceSoft,
                                              borderRadius:
                                                  BorderRadius.circular(15),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  comment['authorDisplayName']
                                                          ?.toString() ??
                                                      'Yezor user',
                                                  style: const TextStyle(
                                                    color: YezorColors.text,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  comment['text']?.toString() ??
                                                      '',
                                                  style: const TextStyle(
                                                    color: YezorColors
                                                        .textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: controller,
                                minLines: 1,
                                maxLines: 4,
                                style: const TextStyle(color: YezorColors.text),
                                decoration: InputDecoration(
                                  hintText: 'Write a comment...',
                                  filled: true,
                                  fillColor: YezorColors.surface,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: const BorderSide(
                                      color: YezorColors.border,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            SizedBox(
                              width: 52,
                              height: 52,
                              child: FilledButton(
                                onPressed: sending ? null : sendComment,
                                style: FilledButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                ),
                                child: sending
                                    ? const SizedBox(
                                        width: 19,
                                        height: 19,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.arrow_upward_rounded),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(controller.dispose);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _loadAuthor(),
      builder: (context, authorSnapshot) {
        final author = authorSnapshot.data ?? <String, dynamic>{};

        final isOwner =
            _authorId.isNotEmpty && _authorId == widget.currentUserId;

        final caption = (widget.post['caption'] ?? widget.post['content'] ?? '')
            .toString()
            .trim();

        final imageUrl = widget.post['imageUrl']?.toString() ?? '';

        final isShared =
            widget.post['type'] == 'share' ||
            widget.post['postType'] == 'share';

        return Container(
          margin: const EdgeInsets.only(top: 14),
          decoration: BoxDecoration(
            color: YezorColors.surface,
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: YezorColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 14, 8, 12),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => widget.onOpenProfile(_authorId),
                      child: _WallAvatar(
                        url: widget.photo(author),
                        initial: widget.initial(author),
                        size: 48,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => widget.onOpenProfile(_authorId),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.name(author),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: YezorColors.text,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                if (widget.verified(author)) ...[
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.verified_rounded,
                                    color: YezorColors.primary,
                                    size: 17,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isShared
                                  ? '${widget.timeAgo(widget.post['createdAt'])} · Shared a post'
                                  : widget.timeAgo(widget.post['createdAt']),
                              style: const TextStyle(
                                color: YezorColors.textMuted,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_horiz_rounded),
                      onSelected: (value) {
                        if (value == 'delete') {
                          _deletePost();
                        } else if (value == 'report') {
                          widget.onMessage('Post reported for review.');
                        }
                      },
                      itemBuilder: (context) => [
                        if (isOwner)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_outline_rounded,
                                  color: YezorColors.danger,
                                ),
                                SizedBox(width: 10),
                                Text('Delete post'),
                              ],
                            ),
                          )
                        else
                          const PopupMenuItem(
                            value: 'report',
                            child: Row(
                              children: [
                                Icon(Icons.flag_outlined),
                                SizedBox(width: 10),
                                Text('Report post'),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (caption.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 15),
                  child: Text(
                    caption,
                    style: const TextStyle(
                      color: YezorColors.text,
                      fontSize: 17,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (imageUrl.isNotEmpty)
                GestureDetector(
                  onDoubleTap: _toggleLike,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => _WallImageViewer(imageUrl: imageUrl),
                      ),
                    );
                  },
                  child: Image.network(
                    imageUrl,
                    width: double.infinity,
                    height: 330,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              if (isShared)
                _SharedPostPreview(
                  post: widget.post,
                  onOpenProfile: widget.onOpenProfile,
                ),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _likesStream,
                builder: (context, snapshot) {
                  final likes = snapshot.data?.docs ?? [];

                  final likedByMe = likes.any(
                    (document) =>
                        document.id == widget.currentUserId ||
                        document.data()['userId'] == widget.currentUserId,
                  );

                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _commentsStream,
                    builder: (context, commentSnapshot) {
                      final comments = commentSnapshot.data?.docs ?? [];
                      final preview = comments.take(3).toList();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (likes.isNotEmpty || comments.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      likedByMe
                                          ? likes.length == 1
                                                ? 'You liked this'
                                                : 'You and ${likes.length - 1} others'
                                          : '${likes.length} ${likes.length == 1 ? 'like' : 'likes'}',
                                      style: TextStyle(
                                        color: likedByMe
                                            ? YezorColors.primary
                                            : YezorColors.textMuted,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${comments.length} ${comments.length == 1 ? 'comment' : 'comments'}',
                                    style: const TextStyle(
                                      color: YezorColors.textMuted,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (preview.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 3, 16, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final document in preview)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text:
                                                  '${document.data()['authorDisplayName'] ?? 'Yezor user'}  ',
                                              style: const TextStyle(
                                                color: YezorColors.text,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            TextSpan(
                                              text:
                                                  document
                                                      .data()['text']
                                                      ?.toString() ??
                                                  '',
                                              style: const TextStyle(
                                                color:
                                                    YezorColors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  if (comments.length > 3)
                                    GestureDetector(
                                      onTap: _openComments,
                                      child: Text(
                                        'View all ${comments.length} comments',
                                        style: const TextStyle(
                                          color: YezorColors.textMuted,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          const Divider(height: 1),
                          Row(
                            children: [
                              Expanded(
                                child: _PostAction(
                                  icon: likedByMe
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  label: likedByMe ? 'Liked' : 'Like',
                                  active: likedByMe,
                                  loading: _likeBusy,
                                  onTap: _toggleLike,
                                ),
                              ),
                              Expanded(
                                child: _PostAction(
                                  icon: Icons.chat_bubble_outline_rounded,
                                  label: 'Comment',
                                  onTap: _openComments,
                                ),
                              ),
                              Expanded(
                                child: _PostAction(
                                  icon: Icons.ios_share_rounded,
                                  label: 'Share',
                                  loading: _shareBusy,
                                  onTap: _sharePost,
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SharedPostPreview extends StatelessWidget {
  const _SharedPostPreview({required this.post, required this.onOpenProfile});

  final Map<String, dynamic> post;
  final ValueChanged<String> onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final originalAuthorId = post['originalAuthorId']?.toString() ?? '';

    final imageUrl = post['originalImageUrl']?.toString() ?? '';
    final caption = post['originalCaption']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      decoration: BoxDecoration(
        color: YezorColors.background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: YezorColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            onTap: () => onOpenProfile(originalAuthorId),
            leading: _WallAvatar(
              url: post['originalAuthorPhotoUrl']?.toString() ?? '',
              initial: (post['originalAuthorDisplayName']?.toString() ?? 'Z')[0]
                  .toUpperCase(),
              size: 42,
            ),
            title: Text(
              post['originalAuthorDisplayName']?.toString() ?? 'Yezor user',
              style: const TextStyle(
                color: YezorColors.text,
                fontWeight: FontWeight.w900,
              ),
            ),
            subtitle: const Text('Original post'),
          ),
          if (caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 13),
              child: Text(
                caption,
                style: const TextStyle(
                  color: YezorColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (imageUrl.isNotEmpty)
            Image.network(
              imageUrl,
              width: double.infinity,
              height: 250,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}

class _WallHeader extends StatelessWidget {
  const _WallHeader({required this.onSearch, required this.onNotifications});

  final VoidCallback onSearch;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• Yezor',
                  style: TextStyle(
                    color: YezorColors.text,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.2,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Your community, your space.',
                  style: TextStyle(
                    color: YezorColors.textMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          _HeaderIcon(icon: Icons.search_rounded, onTap: onSearch),
          const SizedBox(width: 9),
          StreamBuilder<int>(
            stream: NotificationRepository().unreadCountStream(),
            builder: (context, snapshot) {
              return _HeaderIcon(
                icon: Icons.notifications_none_rounded,
                onTap: onNotifications,
                badgeCount: snapshot.data ?? 0,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: YezorColors.surface,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            border: Border.all(color: YezorColors.border),
            borderRadius: BorderRadius.circular(17),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Icon(icon, color: YezorColors.text),
              if (badgeCount > 0)
                Positioned(
                  top: 5,
                  right: 4,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: YezorColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      badgeCount > 99 ? '99+' : '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                      ),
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

class _CreatePostCard extends StatelessWidget {
  const _CreatePostCard({
    required this.photoUrl,
    required this.initial,
    required this.onTap,
  });

  final String photoUrl;
  final String initial;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: YezorColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: YezorColors.border),
      ),
      child: Row(
        children: [
          _WallAvatar(url: photoUrl, initial: initial, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(99),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 15,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: YezorColors.border),
                ),
                child: const Text(
                  'What’s on your mind?',
                  style: TextStyle(
                    color: YezorColors.textMuted,
                    fontWeight: FontWeight.w700,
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

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onPhoto, required this.onThread});

  final VoidCallback onPhoto;
  final VoidCallback onThread;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: YezorColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: YezorColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextButton.icon(
              onPressed: onPhoto,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Photo'),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              onPressed: onThread,
              icon: const Icon(Icons.notes_rounded),
              label: const Text('Thread'),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.favorite_border_rounded),
              label: const Text('Date'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PostAction extends StatelessWidget {
  const _PostAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: loading ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              const SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(
                icon,
                size: 22,
                color: active ? YezorColors.primary : YezorColors.textSecondary,
              ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: active ? YezorColors.primary : YezorColors.textSecondary,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WallAvatar extends StatelessWidget {
  const _WallAvatar({
    required this.url,
    required this.initial,
    required this.size,
  });

  final String url;
  final String initial;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (url.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _placeholder(),
        ),
      );
    }

    return _placeholder();
  }

  Widget _placeholder() {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: YezorColors.surfaceSoft,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initial.isEmpty ? 'Z' : initial,
        style: const TextStyle(
          color: YezorColors.primary,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _WallImageViewer extends StatelessWidget {
  const _WallImageViewer({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: Image.network(imageUrl, fit: BoxFit.contain),
              ),
            ),
          ),
          SafeArea(
            child: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(
                Icons.close_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
