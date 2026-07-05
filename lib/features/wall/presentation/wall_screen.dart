import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/zenya_theme.dart';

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
  final TextEditingController _commentController = TextEditingController();

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _feedSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _commentSubscription;

  Map<String, dynamic>? _profile;

  List<Map<String, dynamic>> _posts = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _comments = <Map<String, dynamic>>[];

  bool _loading = true;
  bool _posting = false;
  bool _commenting = false;

  File? _selectedImage;
  Map<String, dynamic>? _selectedPost;

  @override
  void initState() {
    super.initState();

    _loadProfile();
    _listenToFeed();
  }

  @override
  void dispose() {
    _feedSubscription?.cancel();
    _commentSubscription?.cancel();

    _postController.dispose();
    _commentController.dispose();

    super.dispose();
  }

  Future<void> _loadProfile() async {
    final String? uid = _auth.currentUser?.uid;

    if (uid == null) {
      return;
    }

    try {
      final DocumentSnapshot<Map<String, dynamic>> snapshot = await _db
          .collection('users')
          .doc(uid)
          .get();

      if (!mounted) {
        return;
      }

      if (snapshot.exists) {
        setState(() {
          _profile = <String, dynamic>{'id': snapshot.id, ...?snapshot.data()};
        });
      }
    } catch (_) {
      // Keep the wall usable if profile loading temporarily fails.
    }
  }

  void _listenToFeed() {
    if (mounted) {
      setState(() {
        _loading = true;
      });
    }

    final Query<Map<String, dynamic>> query = _db
        .collection('wallPosts')
        .orderBy('createdAt', descending: true);

    _feedSubscription = query.snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snapshot) async {
        final List<Map<String, dynamic>> loaded = <Map<String, dynamic>>[];

        for (final QueryDocumentSnapshot<Map<String, dynamic>> document
            in snapshot.docs) {
          final Map<String, dynamic> postData = document.data();

          Map<String, dynamic> userData = <String, dynamic>{};

          final dynamic userId = postData['userId'] ?? postData['authorId'];

          if (userId != null && userId.toString().trim().isNotEmpty) {
            try {
              final DocumentSnapshot<Map<String, dynamic>> userSnapshot =
                  await _db.collection('users').doc(userId.toString()).get();

              if (userSnapshot.exists) {
                userData = <String, dynamic>{
                  'id': userSnapshot.id,
                  ...?userSnapshot.data(),
                };
              }
            } catch (_) {
              userData = <String, dynamic>{};
            }
          }

          final bool liked = await _hasLikedPost(document.id);

          loaded.add(<String, dynamic>{
            'id': document.id,
            ...postData,
            'user': userData,
            'liked': liked,
          });
        }

        if (!mounted) {
          return;
        }

        setState(() {
          _posts = loaded;
          _loading = false;
        });
      },
      onError: (Object error) {
        if (!mounted) {
          return;
        }

        setState(() {
          _loading = false;
        });

        _showMessage('Unable to load the community wall right now.');
      },
    );
  }

  Future<bool> _hasLikedPost(String postId) async {
    final String? uid = _auth.currentUser?.uid;

    if (uid == null) {
      return false;
    }

    try {
      final DocumentSnapshot<Map<String, dynamic>> snapshot = await _db
          .collection('wallPosts')
          .doc(postId)
          .collection('likes')
          .doc(uid)
          .get();

      return snapshot.exists;
    } catch (_) {
      return false;
    }
  }

  String _getName(Map<String, dynamic>? user) {
    final dynamic displayName = user?['displayName'];

    if (displayName is String && displayName.trim().isNotEmpty) {
      return displayName.trim();
    }

    final dynamic fullName = user?['fullName'];

    if (fullName is String && fullName.trim().isNotEmpty) {
      return fullName.trim();
    }

    final dynamic firstName = user?['firstName'];

    if (firstName is String && firstName.trim().isNotEmpty) {
      return firstName.trim();
    }

    return 'User';
  }

  String _getInitial(Map<String, dynamic>? user) {
    final String name = _getName(user);

    if (name.trim().isEmpty) {
      return 'U';
    }

    return name.trim().substring(0, 1).toUpperCase();
  }

  String _getUserPhoto(Map<String, dynamic>? user) {
    final dynamic mainPhotoUrl = user?['mainPhotoUrl'];

    if (mainPhotoUrl is String && mainPhotoUrl.trim().isNotEmpty) {
      return mainPhotoUrl.trim();
    }

    final dynamic photoUrl = user?['photoUrl'];

    if (photoUrl is String && photoUrl.trim().isNotEmpty) {
      return photoUrl.trim();
    }

    final dynamic photos = user?['photos'];

    if (photos is List && photos.isNotEmpty) {
      final dynamic firstPhoto = photos.first;

      if (firstPhoto is String && firstPhoto.trim().isNotEmpty) {
        return firstPhoto.trim();
      }

      if (firstPhoto is Map) {
        final dynamic nestedPhotoUrl = firstPhoto['photoUrl'];

        if (nestedPhotoUrl is String && nestedPhotoUrl.trim().isNotEmpty) {
          return nestedPhotoUrl.trim();
        }

        final dynamic nestedUrl = firstPhoto['url'];

        if (nestedUrl is String && nestedUrl.trim().isNotEmpty) {
          return nestedUrl.trim();
        }
      }
    }

    return '';
  }

  bool _isVerified(Map<String, dynamic>? user) {
    return user?['verified'] == true || user?['isVerified'] == true;
  }

  String _timeAgo(dynamic timestamp) {
    DateTime? date;

    if (timestamp is Timestamp) {
      date = timestamp.toDate();
    } else if (timestamp is DateTime) {
      date = timestamp;
    }

    if (date == null) {
      return 'Just now';
    }

    final Duration difference = DateTime.now().difference(date);

    if (difference.inSeconds < 60) {
      return 'Just now';
    }

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m';
    }

    if (difference.inHours < 24) {
      return '${difference.inHours}h';
    }

    if (difference.inDays < 7) {
      return '${difference.inDays}d';
    }

    final int weeks = (difference.inDays / 7).floor();

    return '${weeks}w';
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: ZenyaColors.card,
          content: Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
  }

  Future<void> _pickImage({bool openComposer = true}) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
      );

      if (image == null || !mounted) {
        return;
      }

      setState(() {
        _selectedImage = File(image.path);
      });

      if (openComposer) {
        _openPostSheet();
      }
    } catch (_) {
      _showMessage('Unable to open your photo library.');
    }
  }

  Future<String> _uploadPostImage({
    required String uid,
    required String postId,
    required File file,
  }) async {
    final String extension = file.path.toLowerCase().endsWith('.png')
        ? 'png'
        : 'jpg';

    final Reference reference = _storage.ref(
      'wallPosts/$uid/$postId/post_image.$extension',
    );

    final UploadTask task = reference.putFile(file);

    await task;

    return reference.getDownloadURL();
  }

  Future<void> _createPost() async {
    final String? uid = _auth.currentUser?.uid;
    final String caption = _postController.text.trim();

    if (uid == null) {
      _showMessage('Please sign in again.');
      return;
    }

    if (caption.isEmpty && _selectedImage == null) {
      _showMessage('Write something or upload a photo.');
      return;
    }

    if (_selectedImage != null && caption.isEmpty) {
      _showMessage('Please add a caption for your photo.');
      return;
    }

    setState(() {
      _posting = true;
    });

    try {
      final DocumentReference<Map<String, dynamic>> postReference = _db
          .collection('wallPosts')
          .doc();

      String imageUrl = '';

      if (_selectedImage != null) {
        imageUrl = await _uploadPostImage(
          uid: uid,
          postId: postReference.id,
          file: _selectedImage!,
        );
      }

      final String displayName = _getName(_profile);
      final String authorPhotoUrl = _getUserPhoto(_profile);

      await postReference.set(<String, dynamic>{
        'postId': postReference.id,
        'userId': uid,
        'authorId': uid,
        'authorDisplayName': displayName,
        'authorPhotoUrl': authorPhotoUrl,
        'content': caption,
        'caption': caption,
        'imageUrl': imageUrl,
        'images': imageUrl.isNotEmpty ? <String>[imageUrl] : <String>[],
        'type': imageUrl.isNotEmpty ? 'photo' : 'text',
        'postType': imageUrl.isNotEmpty ? 'image' : 'text',
        'likeCount': 0,
        'commentCount': 0,
        'shareCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      _postController.clear();

      if (!mounted) {
        return;
      }

      setState(() {
        _selectedImage = null;
      });

      Navigator.of(context).pop();

      _showMessage('Your post is live.');
    } catch (error) {
      _showMessage(
        'Post failed. Please check Firebase Storage and Firestore rules.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _posting = false;
        });
      }
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> post) async {
    final String? uid = _auth.currentUser?.uid;

    if (uid == null) {
      return;
    }

    final String postId = post['id'].toString();

    final DocumentReference<Map<String, dynamic>> postReference = _db
        .collection('wallPosts')
        .doc(postId);

    final DocumentReference<Map<String, dynamic>> likeReference = postReference
        .collection('likes')
        .doc(uid);

    final bool liked = post['liked'] == true;

    final int index = _posts.indexWhere(
      (Map<String, dynamic> item) => item['id'] == postId,
    );

    if (index != -1) {
      setState(() {
        final int currentLikeCount =
            (_posts[index]['likeCount'] as num?)?.toInt() ?? 0;

        _posts[index] = <String, dynamic>{
          ..._posts[index],
          'liked': !liked,
          'likeCount': liked
              ? (currentLikeCount - 1).clamp(0, 999999999)
              : currentLikeCount + 1,
        };
      });
    }

    try {
      if (liked) {
        await likeReference.delete();

        await postReference.update(<String, dynamic>{
          'likeCount': FieldValue.increment(-1),
        });
      } else {
        await likeReference.set(<String, dynamic>{
          'userId': uid,
          'postId': postId,
          'createdAt': FieldValue.serverTimestamp(),
        });

        await postReference.update(<String, dynamic>{
          'likeCount': FieldValue.increment(1),
        });
      }
    } catch (_) {
      _showMessage('Unable to update the like.');

      if (index != -1 && mounted) {
        setState(() {
          final int currentLikeCount =
              (_posts[index]['likeCount'] as num?)?.toInt() ?? 0;

          _posts[index] = <String, dynamic>{
            ..._posts[index],
            'liked': liked,
            'likeCount': liked
                ? currentLikeCount + 1
                : (currentLikeCount - 1).clamp(0, 999999999),
          };
        });
      }
    }
  }

  void _openComments(Map<String, dynamic> post) {
    setState(() {
      _selectedPost = post;
      _comments = <Map<String, dynamic>>[];
    });

    _commentSubscription?.cancel();

    final String postId = post['id'].toString();

    _commentSubscription = _db
        .collection('wallPosts')
        .doc(postId)
        .collection('comments')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .listen((QuerySnapshot<Map<String, dynamic>> snapshot) async {
          final List<Map<String, dynamic>> loaded = <Map<String, dynamic>>[];

          for (final QueryDocumentSnapshot<Map<String, dynamic>> document
              in snapshot.docs) {
            final Map<String, dynamic> data = document.data();

            Map<String, dynamic> userData = <String, dynamic>{};

            final dynamic userId = data['userId'] ?? data['authorId'];

            if (userId != null && userId.toString().trim().isNotEmpty) {
              try {
                final DocumentSnapshot<Map<String, dynamic>> userSnapshot =
                    await _db.collection('users').doc(userId.toString()).get();

                if (userSnapshot.exists) {
                  userData = <String, dynamic>{
                    'id': userSnapshot.id,
                    ...?userSnapshot.data(),
                  };
                }
              } catch (_) {
                userData = <String, dynamic>{};
              }
            }

            loaded.add(<String, dynamic>{
              'id': document.id,
              ...data,
              'user': userData,
            });
          }

          if (!mounted) {
            return;
          }

          setState(() {
            _comments = loaded;
          });
        });

    _openCommentsSheet();
  }

  Future<void> _addComment() async {
    final String? uid = _auth.currentUser?.uid;
    final String? postId = _selectedPost?['id']?.toString();
    final String text = _commentController.text.trim();

    if (uid == null || postId == null || text.isEmpty) {
      return;
    }

    setState(() {
      _commenting = true;
    });

    try {
      final DocumentReference<Map<String, dynamic>> commentReference = _db
          .collection('wallPosts')
          .doc(postId)
          .collection('comments')
          .doc();

      await commentReference.set(<String, dynamic>{
        'commentId': commentReference.id,
        'postId': postId,
        'userId': uid,
        'authorId': uid,
        'authorDisplayName': _getName(_profile),
        'authorPhotoUrl': _getUserPhoto(_profile),
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });

      await _db.collection('wallPosts').doc(postId).update(<String, dynamic>{
        'commentCount': FieldValue.increment(1),
      });

      _commentController.clear();
    } catch (_) {
      _showMessage('Unable to post your comment.');
    } finally {
      if (mounted) {
        setState(() {
          _commenting = false;
        });
      }
    }
  }

  void _clearComposer() {
    _postController.clear();

    if (mounted) {
      setState(() {
        _selectedImage = null;
      });
    }
  }

  void _openPostSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter modalSetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                decoration: const BoxDecoration(
                  color: ZenyaColors.background,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(ZenyaRadius.xl),
                  ),
                  border: Border(top: BorderSide(color: ZenyaColors.border)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: ZenyaColors.border,
                            borderRadius: BorderRadius.circular(100),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                _selectedImage == null
                                    ? 'Create post'
                                    : 'Create photo post',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () {
                                _clearComposer();
                                Navigator.of(sheetContext).pop();
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _postController,
                          minLines: 4,
                          maxLines: 8,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            height: 1.4,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: ZenyaColors.surface,
                            hintText: _selectedImage == null
                                ? 'Share something with the community...'
                                : 'Add a caption for your photo...',
                            hintStyle: const TextStyle(
                              color: ZenyaColors.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                ZenyaRadius.large,
                              ),
                              borderSide: const BorderSide(
                                color: ZenyaColors.border,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                ZenyaRadius.large,
                              ),
                              borderSide: const BorderSide(
                                color: ZenyaColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                ZenyaRadius.large,
                              ),
                              borderSide: const BorderSide(
                                color: ZenyaColors.primary,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (_selectedImage != null)
                          Column(
                            children: <Widget>[
                              Stack(
                                children: <Widget>[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      ZenyaRadius.large,
                                    ),
                                    child: Image.file(
                                      _selectedImage!,
                                      height: 300,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  Positioned(
                                    top: 10,
                                    right: 10,
                                    child: Material(
                                      color: Colors.black.withValues(
                                        alpha: 0.72,
                                      ),
                                      shape: const CircleBorder(),
                                      child: IconButton(
                                        onPressed: () {
                                          setState(() {
                                            _selectedImage = null;
                                          });

                                          modalSetState(() {});
                                        },
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        else
                          InkWell(
                            borderRadius: BorderRadius.circular(
                              ZenyaRadius.large,
                            ),
                            onTap: () async {
                              await _pickImage(openComposer: false);

                              modalSetState(() {});
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              decoration: BoxDecoration(
                                color: ZenyaColors.surface,
                                borderRadius: BorderRadius.circular(
                                  ZenyaRadius.large,
                                ),
                                border: Border.all(color: ZenyaColors.border),
                              ),
                              child: const Column(
                                children: <Widget>[
                                  Icon(
                                    Icons.add_photo_alternate_rounded,
                                    color: ZenyaColors.primary,
                                    size: 34,
                                  ),
                                  SizedBox(height: 9),
                                  Text(
                                    'Add a photo',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Photo posts require a caption',
                                    style: TextStyle(
                                      color: ZenyaColors.textMuted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: ElevatedButton(
                            onPressed: _posting ? null : _createPost,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ZenyaColors.primary,
                              foregroundColor: Colors.black,
                              disabledBackgroundColor: ZenyaColors.border,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  ZenyaRadius.medium,
                                ),
                              ),
                            ),
                            child: _posting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: ZenyaColors.background,
                                    ),
                                  )
                                : const Text(
                                    'Post',
                                    style: TextStyle(
                                      fontSize: 15,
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
      if (!_posting) {
        _clearComposer();
      }
    });
  }

  void _openCommentsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter modalSetState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.84,
              decoration: const BoxDecoration(
                color: ZenyaColors.background,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(ZenyaRadius.xl),
                ),
                border: Border(top: BorderSide(color: ZenyaColors.border)),
              ),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: SafeArea(
                top: false,
                child: Column(
                  children: <Widget>[
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: ZenyaColors.border,
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        const Expanded(
                          child: Text(
                            'Comments',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            _commentSubscription?.cancel();

                            setState(() {
                              _selectedPost = null;
                              _comments = <Map<String, dynamic>>[];
                            });

                            Navigator.of(sheetContext).pop();
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: _comments.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    color: ZenyaColors.textMuted,
                                    size: 42,
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'No comments yet',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  SizedBox(height: 5),
                                  Text(
                                    'Start the conversation.',
                                    style: TextStyle(
                                      color: ZenyaColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              itemCount: _comments.length,
                              itemBuilder: (BuildContext context, int index) {
                                return _CommentItem(
                                  comment: _comments[index],
                                  getName: _getName,
                                  getUserPhoto: _getUserPhoto,
                                  isVerified: _isVerified,
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: _commentController,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: ZenyaColors.surface,
                              hintText: 'Write a comment...',
                              hintStyle: const TextStyle(
                                color: ZenyaColors.textMuted,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  ZenyaRadius.medium,
                                ),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 54,
                          height: 54,
                          child: ElevatedButton(
                            onPressed: _commenting ? null : _addComment,
                            style: ElevatedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              backgroundColor: ZenyaColors.primary,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  ZenyaRadius.medium,
                                ),
                              ),
                            ),
                            child: _commenting
                                ? const SizedBox(
                                    width: 19,
                                    height: 19,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: ZenyaColors.background,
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
            );
          },
        );
      },
    );
  }

  Future<void> _refresh() async {
    await _loadProfile();
  }

  @override
  Widget build(BuildContext context) {
    final String myPhoto = _getUserPhoto(_profile);

    if (_loading) {
      return const Scaffold(
        backgroundColor: ZenyaColors.background,
        body: Center(
          child: CircularProgressIndicator(color: ZenyaColors.primary),
        ),
      );
    }

    return Scaffold(
      backgroundColor: ZenyaColors.background,
      floatingActionButton: FloatingActionButton(
        backgroundColor: ZenyaColors.primary,
        foregroundColor: Colors.black,
        elevation: 8,
        onPressed: _openPostSheet,
        child: const Icon(Icons.add_rounded, size: 32),
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _Header(
              onSearchTap: () {
                _showMessage('Wall search is coming soon.');
              },
              onNotificationTap: () {
                _showMessage('Notifications are coming soon.');
              },
            ),
            Expanded(
              child: RefreshIndicator(
                color: ZenyaColors.primary,
                backgroundColor: ZenyaColors.card,
                onRefresh: _refresh,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 110),
                  itemCount: _posts.length + 1,
                  itemBuilder: (BuildContext context, int index) {
                    if (index == 0) {
                      return Column(
                        children: <Widget>[
                          _CreatePostCard(
                            myPhoto: myPhoto,
                            initial: _getInitial(_profile),
                            onTap: _openPostSheet,
                          ),
                          _QuickRow(
                            onPhoto: () {
                              _pickImage(openComposer: true);
                            },
                            onThread: _openPostSheet,
                            onDate: () {
                              _showMessage('Date posts are coming soon.');
                            },
                          ),
                          if (_posts.isEmpty) const _EmptyWall(),
                        ],
                      );
                    }

                    final Map<String, dynamic> post = _posts[index - 1];

                    return _PostCard(
                      post: post,
                      getName: _getName,
                      getInitial: _getInitial,
                      getUserPhoto: _getUserPhoto,
                      isVerified: _isVerified,
                      timeAgo: _timeAgo,
                      onLike: () {
                        _toggleLike(post);
                      },
                      onComment: () {
                        _openComments(post);
                      },
                      onShare: () {
                        _showMessage('Sharing is coming soon.');
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSearchTap, required this.onNotificationTap});

  final VoidCallback onSearchTap;
  final VoidCallback onNotificationTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 88,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: const BoxDecoration(
        color: ZenyaColors.background,
        border: Border(bottom: BorderSide(color: ZenyaColors.border)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Row(
              children: <Widget>[
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: ZenyaColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'zenya',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.5,
                  ),
                ),
              ],
            ),
          ),
          _HeaderButton(icon: Icons.search_rounded, onTap: onSearchTap),
          const SizedBox(width: 8),
          _HeaderButton(
            icon: Icons.notifications_none_rounded,
            onTap: onNotificationTap,
          ),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ZenyaColors.surface,
      borderRadius: BorderRadius.circular(ZenyaRadius.medium),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ZenyaRadius.medium),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _CreatePostCard extends StatelessWidget {
  const _CreatePostCard({
    required this.myPhoto,
    required this.initial,
    required this.onTap,
  });

  final String myPhoto;
  final String initial;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: ZenyaColors.surface,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      child: Row(
        children: <Widget>[
          _Avatar(
            url: myPhoto,
            initial: initial,
            size: 44,
            roundedSquare: false,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Material(
              color: ZenyaColors.card,
              borderRadius: BorderRadius.circular(ZenyaRadius.xl),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(ZenyaRadius.xl),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Text(
                    "What's on your mind?",
                    style: TextStyle(
                      color: ZenyaColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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

class _QuickRow extends StatelessWidget {
  const _QuickRow({
    required this.onPhoto,
    required this.onThread,
    required this.onDate,
  });

  final VoidCallback onPhoto;
  final VoidCallback onThread;
  final VoidCallback onDate;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: ZenyaColors.surface,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Row(
        children: <Widget>[
          _QuickButton(
            icon: Icons.photo_outlined,
            label: 'Photo',
            onTap: onPhoto,
          ),
          const SizedBox(width: 9),
          _QuickButton(
            icon: Icons.notes_rounded,
            label: 'Thread',
            onTap: onThread,
          ),
          const SizedBox(width: 9),
          _QuickButton(
            icon: Icons.favorite_border_rounded,
            label: 'Date',
            onTap: onDate,
          ),
        ],
      ),
    );
  }
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: ZenyaColors.card,
        borderRadius: BorderRadius.circular(ZenyaRadius.medium),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(ZenyaRadius.medium),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, color: ZenyaColors.primary, size: 18),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: ZenyaColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    required this.getName,
    required this.getInitial,
    required this.getUserPhoto,
    required this.isVerified,
    required this.timeAgo,
    required this.onLike,
    required this.onComment,
    required this.onShare,
  });

  final Map<String, dynamic> post;

  final String Function(Map<String, dynamic>? user) getName;

  final String Function(Map<String, dynamic>? user) getInitial;

  final String Function(Map<String, dynamic>? user) getUserPhoto;

  final bool Function(Map<String, dynamic>? user) isVerified;

  final String Function(dynamic timestamp) timeAgo;

  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> user = post['user'] is Map<String, dynamic>
        ? post['user'] as Map<String, dynamic>
        : <String, dynamic>{};

    final String avatarUrl = getUserPhoto(user);

    final dynamic images = post['images'];

    String imageToShow = '';

    final dynamic directImageUrl = post['imageUrl'];

    if (directImageUrl is String && directImageUrl.trim().isNotEmpty) {
      imageToShow = directImageUrl.trim();
    } else if (images is List && images.isNotEmpty) {
      final dynamic firstImage = images.first;

      if (firstImage is String) {
        imageToShow = firstImage;
      }
    }

    final String caption = (post['caption'] ?? post['content'] ?? '')
        .toString()
        .trim();

    final bool liked = post['liked'] == true;

    final int likeCount = (post['likeCount'] as num?)?.toInt() ?? 0;

    final int commentCount = (post['commentCount'] as num?)?.toInt() ?? 0;

    final String city = user['city']?.toString().trim().isNotEmpty == true
        ? user['city'].toString()
        : 'Zenya community';

    return Container(
      margin: const EdgeInsets.only(top: 9),
      decoration: const BoxDecoration(
        color: ZenyaColors.surface,
        border: Border(
          top: BorderSide(color: ZenyaColors.border),
          bottom: BorderSide(color: ZenyaColors.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 10, 13),
            child: Row(
              children: <Widget>[
                _Avatar(
                  url: avatarUrl,
                  initial: getInitial(user),
                  size: 46,
                  roundedSquare: true,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              getName(user),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          if (isVerified(user)) ...<Widget>[
                            const SizedBox(width: 5),
                            const Icon(
                              Icons.verified_rounded,
                              color: ZenyaColors.primary,
                              size: 16,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${timeAgo(post['createdAt'])}  •  $city',
                        style: const TextStyle(
                          color: ZenyaColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {},
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: ZenyaColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                caption,
                style: const TextStyle(
                  color: ZenyaColors.text,
                  fontSize: 15,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          if (imageToShow.isNotEmpty)
            GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _FullScreenImage(imageUrl: imageToShow),
                  ),
                );
              },
              child: Image.network(
                imageToShow,
                width: double.infinity,
                height: 380,
                fit: BoxFit.cover,
                loadingBuilder:
                    (
                      BuildContext context,
                      Widget child,
                      ImageChunkEvent? progress,
                    ) {
                      if (progress == null) {
                        return child;
                      }

                      return Container(
                        height: 380,
                        color: ZenyaColors.card,
                        alignment: Alignment.center,
                        child: const CircularProgressIndicator(
                          color: ZenyaColors.primary,
                        ),
                      );
                    },
                errorBuilder:
                    (
                      BuildContext context,
                      Object error,
                      StackTrace? stackTrace,
                    ) {
                      return Container(
                        height: 300,
                        color: ZenyaColors.card,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.broken_image_outlined,
                          color: ZenyaColors.textMuted,
                          size: 38,
                        ),
                      );
                    },
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  '$likeCount ${likeCount == 1 ? 'like' : 'likes'}',
                  style: const TextStyle(
                    color: ZenyaColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$commentCount '
                  '${commentCount == 1 ? 'comment' : 'comments'}',
                  style: const TextStyle(
                    color: ZenyaColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: ZenyaColors.border),
          SizedBox(
            height: 48,
            child: Row(
              children: <Widget>[
                _ActionButton(
                  icon: liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: liked ? 'Liked' : 'Like',
                  active: liked,
                  onTap: onLike,
                ),
                _ActionButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Comment',
                  active: false,
                  onTap: onComment,
                ),
                _ActionButton(
                  icon: Icons.ios_share_rounded,
                  label: 'Share',
                  active: false,
                  onTap: onShare,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = active
        ? ZenyaColors.primary
        : ZenyaColors.textSecondary;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, color: color, size: 19),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommentItem extends StatelessWidget {
  const _CommentItem({
    required this.comment,
    required this.getName,
    required this.getUserPhoto,
    required this.isVerified,
  });

  final Map<String, dynamic> comment;

  final String Function(Map<String, dynamic>? user) getName;

  final String Function(Map<String, dynamic>? user) getUserPhoto;

  final bool Function(Map<String, dynamic>? user) isVerified;

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> user = comment['user'] is Map<String, dynamic>
        ? comment['user'] as Map<String, dynamic>
        : <String, dynamic>{};

    final String name = getName(user);

    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _Avatar(
            url: getUserPhoto(user),
            initial: name.isEmpty ? 'U' : name.substring(0, 1).toUpperCase(),
            size: 36,
            roundedSquare: false,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(13, 10, 13, 11),
              decoration: BoxDecoration(
                color: ZenyaColors.card,
                borderRadius: BorderRadius.circular(ZenyaRadius.medium),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (isVerified(user)) ...<Widget>[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.verified_rounded,
                          color: ZenyaColors.primary,
                          size: 14,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    comment['text']?.toString() ?? '',
                    style: const TextStyle(
                      color: ZenyaColors.textSecondary,
                      fontSize: 13,
                      height: 1.4,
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
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.url,
    required this.initial,
    required this.size,
    required this.roundedSquare,
  });

  final String url;
  final String initial;
  final double size;
  final bool roundedSquare;

  @override
  Widget build(BuildContext context) {
    final double radius = roundedSquare ? 14 : size / 2;

    if (url.trim().isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder:
              (BuildContext context, Object error, StackTrace? stackTrace) {
                return _buildPlaceholder(radius);
              },
        ),
      );
    }

    return _buildPlaceholder(radius);
  }

  Widget _buildPlaceholder(double radius) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ZenyaColors.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: ZenyaColors.border),
      ),
      alignment: Alignment.center,
      child: Text(
        initial.trim().isEmpty ? 'U' : initial,
        style: const TextStyle(
          color: ZenyaColors.primary,
          fontSize: 16,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _EmptyWall extends StatelessWidget {
  const _EmptyWall();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(30, 72, 30, 60),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.dynamic_feed_outlined,
            color: ZenyaColors.textMuted,
            size: 48,
          ),
          SizedBox(height: 16),
          Text(
            'The wall is quiet',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
          SizedBox(height: 7),
          Text(
            'Be the first to share something with the Zenya community.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: ZenyaColors.textMuted,
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenImage extends StatelessWidget {
  const _FullScreenImage({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ZenyaColors.background,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder:
                      (
                        BuildContext context,
                        Object error,
                        StackTrace? stackTrace,
                      ) {
                        return const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white54,
                          size: 50,
                        );
                      },
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Material(
                color: Colors.black.withValues(alpha: 0.65),
                shape: const CircleBorder(),
                child: IconButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
