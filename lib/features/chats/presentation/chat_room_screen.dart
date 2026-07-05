// ignore_for_file: unused_field

import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/zenya_theme.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.chatId,
    required this.otherUserId,
    required this.name,
  });

  final String chatId;
  final String otherUserId;
  final String name;

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  static const Color background = ZenyaColors.background;
  static const Color surface = ZenyaColors.surface;
  static const Color card = ZenyaColors.card;
  static const Color border = ZenyaColors.border;
  static const Color primary = ZenyaColors.primary;
  static const Color muted = ZenyaColors.textMuted;

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;
  final _picker = ImagePicker();

  final _messageController = TextEditingController();
  final _audioRecorder = AudioRecorder();
  final _audioPlayer = AudioPlayer();

  Timer? _typingTimer;
  Timer? _recordTimer;

  bool _otherTyping = false;
  bool _sending = false;
  bool _recording = false;
  bool _uploadingVoice = false;
  int _recordSeconds = 0;
  String? _playingMessageId;

  String get _uid => _auth.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _listenTyping();
    _markAsRead();
    _markIncomingSeen();

    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingMessageId = null);
    });
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _recordTimer?.cancel();
    _updateTyping(false);
    _messageController.dispose();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  void _listenTyping() {
    _db.collection('chats').doc(widget.chatId).snapshots().listen((snap) {
      if (!snap.exists || !mounted) return;

      final data = snap.data() ?? {};
      final typing = data['typing'];

      setState(() {
        _otherTyping = typing is Map && typing[widget.otherUserId] == true;
      });
    });
  }

  Future<void> _markAsRead() async {
    if (_uid.isEmpty) return;

    try {
      await _db.collection('chats').doc(widget.chatId).update({
        'unreadCounts.$_uid': 0,
      });
    } catch (_) {}
  }

  Future<void> _markIncomingSeen() async {
    if (_uid.isEmpty) return;

    try {
      final snap = await _db
          .collection('chats')
          .doc(widget.chatId)
          .collection('messages')
          .where('receiverId', isEqualTo: _uid)
          .where('seen', isEqualTo: false)
          .get();

      final batch = _db.batch();

      for (final doc in snap.docs) {
        batch.update(doc.reference, {
          'seen': true,
          'seenAt': FieldValue.serverTimestamp(),
        });
      }

      await batch.commit();
    } catch (_) {}
  }

  Future<void> _updateTyping(bool typing) async {
    if (_uid.isEmpty) return;

    try {
      await _db.collection('chats').doc(widget.chatId).update({
        'typing.$_uid': typing,
      });
    } catch (_) {}
  }

  void _onTyping(String value) {
    _updateTyping(value.trim().isNotEmpty);

    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(milliseconds: 1500), () {
      _updateTyping(false);
    });
  }

  Future<void> _sendTextMessage() async {
    final text = _messageController.text.trim();

    if (_uid.isEmpty || text.isEmpty || _sending) return;

    setState(() => _sending = true);
    _messageController.clear();

    try {
      await _sendMessageToFirestore(
        type: 'text',
        text: text,
        lastMessage: text,
      );
    } catch (_) {
      _showMessage('Message failed.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendMessageToFirestore({
    required String type,
    required String lastMessage,
    String text = '',
    String mediaUrl = '',
    String thumbnailUrl = '',
    int audioDurationSeconds = 0,
  }) async {
    final chatRef = _db.collection('chats').doc(widget.chatId);

    await _updateTyping(false);

    await chatRef.collection('messages').add({
      'type': type,
      'text': text,
      'mediaUrl': mediaUrl,
      'imageUrl': type == 'image' ? mediaUrl : '',
      'videoUrl': type == 'video' ? mediaUrl : '',
      'audioUrl': type == 'audio' ? mediaUrl : '',
      'thumbnailUrl': thumbnailUrl,
      'audioDurationSeconds': audioDurationSeconds,
      'senderId': _uid,
      'receiverId': widget.otherUserId,
      'createdAt': FieldValue.serverTimestamp(),
      'delivered': true,
      'deliveredAt': FieldValue.serverTimestamp(),
      'seen': false,
      'seenAt': null,
    });

    await chatRef.set({
      'lastMessage': lastMessage,
      'lastMessageAt': FieldValue.serverTimestamp(),
      'lastMessageSenderId': _uid,
      'typing.$_uid': false,
      'unreadCounts.${widget.otherUserId}': FieldValue.increment(1),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _db.collection('matches').doc(widget.chatId).set({
      'lastMessage': lastMessage,
      'lastMessageAt': FieldValue.serverTimestamp(),
      'lastMessageSenderId': _uid,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<String> _uploadFile({
    required File file,
    required String folder,
    required String extension,
  }) async {
    final ref = _storage.ref(
      'chats/${widget.chatId}/$folder/${DateTime.now().millisecondsSinceEpoch}.$extension',
    );

    await ref.putFile(file);
    return ref.getDownloadURL();
  }

  Future<void> _pickMedia(ImageSource source, {required bool video}) async {
    try {
      final XFile? picked = video
          ? await _picker.pickVideo(source: source)
          : await _picker.pickImage(source: source, imageQuality: 80);

      if (picked == null) return;

      setState(() => _sending = true);

      final file = File(picked.path);
      final url = await _uploadFile(
        file: file,
        folder: video ? 'videos' : 'images',
        extension: video ? 'mp4' : 'jpg',
      );

      await _sendMessageToFirestore(
        type: video ? 'video' : 'image',
        mediaUrl: url,
        lastMessage: video ? '🎥 Video' : '📷 Photo',
      );
    } catch (_) {
      _showMessage(video ? 'Video send failed.' : 'Photo send failed.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _openMediaMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MediaOption(
                  icon: Icons.photo_library_rounded,
                  title: 'Photo from gallery',
                  onTap: () {
                    Navigator.pop(context);
                    _pickMedia(ImageSource.gallery, video: false);
                  },
                ),
                _MediaOption(
                  icon: Icons.camera_alt_rounded,
                  title: 'Take photo',
                  onTap: () {
                    Navigator.pop(context);
                    _pickMedia(ImageSource.camera, video: false);
                  },
                ),
                _MediaOption(
                  icon: Icons.video_library_rounded,
                  title: 'Video from gallery',
                  onTap: () {
                    Navigator.pop(context);
                    _pickMedia(ImageSource.gallery, video: true);
                  },
                ),
                _MediaOption(
                  icon: Icons.videocam_rounded,
                  title: 'Record video',
                  onTap: () {
                    Navigator.pop(context);
                    _pickMedia(ImageSource.camera, video: true);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _startRecording() async {
    if (_recording || _uploadingVoice) return;

    final hasPermission = await _audioRecorder.hasPermission();

    if (!hasPermission) {
      _showMessage('Microphone permission is required.');
      return;
    }

    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/zenya_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _audioRecorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: path,
    );

    setState(() {
      _recording = true;
      _recordSeconds = 0;
    });

    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordSeconds++);
    });
  }

  Future<void> _stopRecordingAndSend() async {
    if (!_recording) return;

    _recordTimer?.cancel();

    final path = await _audioRecorder.stop();

    setState(() {
      _recording = false;
      _uploadingVoice = true;
    });

    if (path == null) {
      setState(() => _uploadingVoice = false);
      _showMessage('Voice note failed.');
      return;
    }

    try {
      final file = File(path);

      final url = await _uploadFile(
        file: file,
        folder: 'voice-notes',
        extension: 'm4a',
      );

      await _sendMessageToFirestore(
        type: 'audio',
        mediaUrl: url,
        audioDurationSeconds: _recordSeconds == 0 ? 1 : _recordSeconds,
        lastMessage: '🎤 Voice note',
      );
    } catch (_) {
      _showMessage('Voice note upload failed.');
    } finally {
      if (mounted) {
        setState(() {
          _recordSeconds = 0;
          _uploadingVoice = false;
        });
      }
    }
  }

  Future<void> _playVoice(String messageId, String url) async {
    try {
      if (_playingMessageId == messageId) {
        await _audioPlayer.stop();
        setState(() => _playingMessageId = null);
        return;
      }

      await _audioPlayer.stop();
      await _audioPlayer.play(UrlSource(url));

      setState(() => _playingMessageId = messageId);
    } catch (_) {
      _showMessage('Voice playback failed.');
      setState(() => _playingMessageId = null);
    }
  }

  String _formatSeconds(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String _time(dynamic value) {
    if (value is! Timestamp) return '';

    final date = value.toDate();
    final hour = date.hour > 12
        ? date.hour - 12
        : date.hour == 0
        ? 12
        : date.hour;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(backgroundColor: surface, content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final stream = _db
        .collection('chats')
        .doc(widget.chatId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .snapshots();

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              name: widget.name,
              subtitle: _otherTyping ? 'Typing...' : 'Matched',
              onBack: () => Navigator.of(context).pop(),
            ),
            if (_recording)
              _StatusBar(
                text:
                    'Recording voice note... ${_formatSeconds(_recordSeconds)}',
              ),
            if (_uploadingVoice)
              const _StatusBar(text: 'Uploading voice note...'),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: stream,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(color: primary),
                    );
                  }

                  final messages = snapshot.data!.docs;

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _markAsRead();
                    _markIncomingSeen();
                  });

                  if (messages.isEmpty) {
                    return const _EmptyMessages();
                  }

                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final doc = messages[index];
                      final data = doc.data();
                      final isMine = data['senderId'] == _uid;

                      return _MessageBubble(
                        messageId: doc.id,
                        isMine: isMine,
                        type: data['type']?.toString() ?? 'text',
                        text: data['text']?.toString() ?? '',
                        mediaUrl:
                            data['mediaUrl']?.toString().isNotEmpty == true
                            ? data['mediaUrl'].toString()
                            : data['imageUrl']?.toString().isNotEmpty == true
                            ? data['imageUrl'].toString()
                            : data['videoUrl']?.toString().isNotEmpty == true
                            ? data['videoUrl'].toString()
                            : data['audioUrl']?.toString() ?? '',
                        time: _time(data['createdAt']),
                        seen: data['seen'] == true,
                        delivered: data['delivered'] == true,
                        audioDuration:
                            (data['audioDurationSeconds'] as num?)?.toInt() ??
                            0,
                        playing: _playingMessageId == doc.id,
                        onPlayVoice: _playVoice,
                      );
                    },
                  );
                },
              ),
            ),
            _InputBar(
              controller: _messageController,
              sending: _sending,
              recording: _recording,
              onChanged: _onTyping,
              onSend: _sendTextMessage,
              onMedia: _openMediaMenu,
              onVoice: _recording ? _stopRecordingAndSend : _startRecording,
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.subtitle,
    required this.onBack,
  });

  final String name;
  final String subtitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 14, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ZenyaColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: ZenyaColors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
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

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10),
      color: ZenyaColors.surface,
      alignment: Alignment.center,
      child: Text(
        text,
        style: const TextStyle(
          color: ZenyaColors.primary,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.messageId,
    required this.isMine,
    required this.type,
    required this.text,
    required this.mediaUrl,
    required this.time,
    required this.seen,
    required this.delivered,
    required this.audioDuration,
    required this.playing,
    required this.onPlayVoice,
  });

  final String messageId;
  final bool isMine;
  final String type;
  final String text;
  final String mediaUrl;
  final String time;
  final bool seen;
  final bool delivered;
  final int audioDuration;
  final bool playing;
  final Future<void> Function(String messageId, String url) onPlayVoice;

  String _formatSeconds(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    Widget content;

    if (type == 'image') {
      content = GestureDetector(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => _FullScreenImage(url: mediaUrl)),
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(
            mediaUrl,
            width: 230,
            height: 280,
            fit: BoxFit.cover,
          ),
        ),
      );
    } else if (type == 'video') {
      content = GestureDetector(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => _VideoViewer(url: mediaUrl)),
          );
        },
        child: Container(
          width: 230,
          height: 180,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ZenyaColors.border),
          ),
          child: const Center(
            child: Icon(
              Icons.play_circle_fill_rounded,
              color: ZenyaColors.primary,
              size: 58,
            ),
          ),
        ),
      );
    } else if (type == 'audio') {
      content = GestureDetector(
        onTap: () => onPlayVoice(messageId, mediaUrl),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              playing ? Icons.stop_circle_rounded : Icons.play_circle_rounded,
              color: isMine ? Colors.black : Colors.white,
              size: 28,
            ),
            const SizedBox(width: 8),
            Text(
              playing ? 'Playing...' : 'Voice note',
              style: TextStyle(
                color: isMine ? Colors.black : Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _formatSeconds(audioDuration),
              style: TextStyle(
                color: isMine ? Colors.black87 : ZenyaColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    } else {
      content = Text(
        text,
        style: TextStyle(
          color: isMine ? Colors.black : Colors.white,
          fontSize: 15,
          height: 1.4,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: isMine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Container(
              constraints: const BoxConstraints(maxWidth: 290),
              padding: type == 'image' || type == 'video'
                  ? const EdgeInsets.all(5)
                  : const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              decoration: BoxDecoration(
                color: isMine ? ZenyaColors.primary : ZenyaColors.card,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(isMine ? 20 : 5),
                  bottomRight: Radius.circular(isMine ? 5 : 20),
                ),
                border: isMine ? null : Border.all(color: ZenyaColors.border),
              ),
              child: content,
            ),
            const SizedBox(height: 4),
            Text(
              isMine
                  ? '$time  ${seen
                        ? '✓✓ Seen'
                        : delivered
                        ? '✓✓ Delivered'
                        : '✓ Sent'}'
                  : time,
              style: const TextStyle(
                color: ZenyaColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.sending,
    required this.recording,
    required this.onChanged,
    required this.onSend,
    required this.onMedia,
    required this.onVoice,
  });

  final TextEditingController controller;
  final bool sending;
  final bool recording;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onMedia;
  final VoidCallback onVoice;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: ZenyaColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            onPressed: onMedia,
            icon: const Icon(
              Icons.add_photo_alternate_rounded,
              color: ZenyaColors.primary,
            ),
          ),
          IconButton(
            onPressed: onVoice,
            icon: Icon(
              recording ? Icons.stop_circle_rounded : Icons.mic_rounded,
              color: recording ? Colors.redAccent : ZenyaColors.primary,
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              minLines: 1,
              maxLines: 5,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Type a message...',
                hintStyle: const TextStyle(color: ZenyaColors.textMuted),
                filled: true,
                fillColor: ZenyaColors.surface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(color: ZenyaColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(color: ZenyaColors.primary),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: sending ? null : onSend,
            child: Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: ZenyaColors.primary,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.arrow_upward_rounded, color: Colors.black),
            ),
          ),
        ],
      ),
    );
  }
}

class _MediaOption extends StatelessWidget {
  const _MediaOption({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: ZenyaColors.primary),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _EmptyMessages extends StatelessWidget {
  const _EmptyMessages();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        'Say hello 👋',
        style: TextStyle(
          color: Colors.white,
          fontSize: 24,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _FullScreenImage extends StatelessWidget {
  const _FullScreenImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(child: Center(child: Image.network(url))),
          ),
          SafeArea(
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoViewer extends StatefulWidget {
  const _VideoViewer({required this.url});

  final String url;

  @override
  State<_VideoViewer> createState() => _VideoViewerState();
}

class _VideoViewerState extends State<_VideoViewer> {
  late final VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();

    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() {});
        _controller.play();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Center(
            child: ready
                ? AspectRatio(
                    aspectRatio: _controller.value.aspectRatio,
                    child: VideoPlayer(_controller),
                  )
                : const CircularProgressIndicator(color: ZenyaColors.primary),
          ),
          SafeArea(
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ),
          if (ready)
            Positioned(
              bottom: 40,
              left: 0,
              right: 0,
              child: Center(
                child: IconButton(
                  onPressed: () {
                    setState(() {
                      _controller.value.isPlaying
                          ? _controller.pause()
                          : _controller.play();
                    });
                  },
                  icon: Icon(
                    _controller.value.isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded,
                    color: Colors.white,
                    size: 58,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
