// ignore_for_file: unused_field

import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/yezor_theme.dart';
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
  static const Color background = YezorColors.background;
  static const Color surface = YezorColors.surface;
  static const Color card = YezorColors.card;
  static const Color border = YezorColors.border;
  static const Color primary = YezorColors.primary;
  static const Color muted = YezorColors.textMuted;

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;
  final _picker = ImagePicker();

  final _messageController = TextEditingController();
  final _audioRecorder = AudioRecorder();
  final _audioPlayer = AudioPlayer();

  Timer? _typingTimer;
  Timer? _recordTimer;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _typingSubscription;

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
    _typingSubscription?.cancel();
    _updateTyping(false);
    _messageController.dispose();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  void _listenTyping() {
    _typingSubscription?.cancel();

    _typingSubscription = _db
        .collection('chats')
        .doc(widget.chatId)
        .snapshots()
        .listen((snap) {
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
      if (mounted) {
        setState(() => _sending = false);
      }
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
    if (_sending || _recording || _uploadingVoice) return;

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
      backgroundColor: YezorColors.surface,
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
        '${dir.path}/yezor_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: YezorColors.surface, content: Text(message)),
    );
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
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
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
    final String initial = name.trim().isEmpty
        ? '?'
        : name.trim()[0].toUpperCase();

    final bool typing = subtitle.toLowerCase().contains('typing');

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 12),
      decoration: BoxDecoration(
        color: YezorColors.background,
        border: const Border(bottom: BorderSide(color: YezorColors.border)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: YezorColors.text.withValues(alpha: 0.025),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Material(
            color: YezorColors.surface,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onBack,
              customBorder: const CircleBorder(),
              child: Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: YezorColors.text,
                  size: 18,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: YezorColors.primary.withValues(alpha: 0.11),
              shape: BoxShape.circle,
              border: Border.all(
                color: YezorColors.primary.withValues(alpha: 0.18),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              initial,
              style: const TextStyle(
                color: YezorColors.primary,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: YezorColors.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.25,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: <Widget>[
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: typing
                            ? YezorColors.primary
                            : YezorColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Text(
                        subtitle,
                        key: ValueKey<String>(subtitle),
                        style: TextStyle(
                          color: typing
                              ? YezorColors.primary
                              : YezorColors.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _ChatHeaderAction(icon: Icons.videocam_outlined, onTap: () {}),
          const SizedBox(width: 7),
          _ChatHeaderAction(icon: Icons.more_horiz_rounded, onTap: () {}),
        ],
      ),
    );
  }
}

class _ChatHeaderAction extends StatelessWidget {
  const _ChatHeaderAction({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: YezorColors.surface,
      borderRadius: BorderRadius.circular(YezorRadius.medium),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(YezorRadius.medium),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            border: Border.all(color: YezorColors.border),
            borderRadius: BorderRadius.circular(YezorRadius.medium),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: YezorColors.text, size: 20),
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: YezorColors.primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(YezorRadius.medium),
        border: Border.all(color: YezorColors.primary.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              color: YezorColors.primary,
              strokeWidth: 2,
            ),
          ),
          const SizedBox(width: 9),
          Text(
            text,
            style: const TextStyle(
              color: YezorColors.primary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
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
    final Color foreground = isMine ? YezorColors.background : YezorColors.text;

    final Color secondaryForeground = isMine
        ? YezorColors.background.withValues(alpha: 0.76)
        : YezorColors.textMuted;

    Widget content;

    if (type == 'image') {
      content = GestureDetector(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => _FullScreenImage(url: mediaUrl),
            ),
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.network(
            mediaUrl,
            width: 238,
            height: 286,
            fit: BoxFit.cover,
            loadingBuilder:
                (
                  BuildContext context,
                  Widget child,
                  ImageChunkEvent? progress,
                ) {
                  if (progress == null) return child;

                  return Container(
                    width: 238,
                    height: 286,
                    color: YezorColors.background,
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(
                      color: YezorColors.primary,
                      strokeWidth: 2,
                    ),
                  );
                },
          ),
        ),
      );
    } else if (type == 'video') {
      content = GestureDetector(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => _VideoViewer(url: mediaUrl),
            ),
          );
        },
        child: Container(
          width: 238,
          height: 184,
          decoration: BoxDecoration(
            color: YezorColors.text,
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: YezorColors.background.withValues(alpha: 0.92),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.play_arrow_rounded,
              color: YezorColors.primary,
              size: 37,
            ),
          ),
        ),
      );
    } else if (type == 'audio') {
      content = GestureDetector(
        onTap: () => onPlayVoice(messageId, mediaUrl),
        child: SizedBox(
          width: 205,
          child: Row(
            children: <Widget>[
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  color: isMine
                      ? YezorColors.background.withValues(alpha: 0.18)
                      : YezorColors.primary.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  color: foreground,
                  size: 24,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      playing ? 'Playing voice note' : 'Voice note',
                      style: TextStyle(
                        color: foreground,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: List<Widget>.generate(
                        13,
                        (int index) => Expanded(
                          child: Container(
                            height: 2 + ((index % 4) * 1.6),
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            decoration: BoxDecoration(
                              color: secondaryForeground.withValues(
                                alpha: 0.55,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Text(
                _formatSeconds(audioDuration),
                style: TextStyle(
                  color: secondaryForeground,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      content = Text(
        text,
        style: TextStyle(
          color: foreground,
          fontSize: 14.5,
          height: 1.42,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    final bool media = type == 'image' || type == 'video';

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: 10,
          left: isMine ? 44 : 0,
          right: isMine ? 0 : 44,
        ),
        child: Column(
          crossAxisAlignment: isMine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              constraints: const BoxConstraints(maxWidth: 294),
              padding: media
                  ? const EdgeInsets.all(4)
                  : const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              decoration: BoxDecoration(
                color: isMine ? YezorColors.primary : YezorColors.surface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(22),
                  topRight: const Radius.circular(22),
                  bottomLeft: Radius.circular(isMine ? 22 : 6),
                  bottomRight: Radius.circular(isMine ? 6 : 22),
                ),
                border: isMine ? null : Border.all(color: YezorColors.border),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: YezorColors.text.withValues(alpha: 0.035),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: content,
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  time,
                  style: const TextStyle(
                    color: YezorColors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (isMine) ...<Widget>[
                  const SizedBox(width: 5),
                  Icon(
                    seen
                        ? Icons.done_all_rounded
                        : delivered
                        ? Icons.done_all_rounded
                        : Icons.done_rounded,
                    size: 14,
                    color: seen ? YezorColors.primary : YezorColors.textMuted,
                  ),
                  if (seen) ...<Widget>[
                    const SizedBox(width: 3),
                    const Text(
                      'Seen',
                      style: TextStyle(
                        color: YezorColors.primary,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ],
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
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
      decoration: BoxDecoration(
        color: YezorColors.background,
        border: const Border(top: BorderSide(color: YezorColors.border)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: YezorColors.text.withValues(alpha: 0.035),
            blurRadius: 18,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          _ComposerAction(
            icon: Icons.add_rounded,
            active: false,
            onTap: onMedia,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              decoration: BoxDecoration(
                color: YezorColors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: YezorColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: controller,
                      onChanged: onChanged,
                      minLines: 1,
                      maxLines: 5,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      style: const TextStyle(
                        color: YezorColors.text,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Message...',
                        hintStyle: TextStyle(
                          color: YezorColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.fromLTRB(16, 14, 8, 14),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: onVoice,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(5, 8, 12, 10),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: Icon(
                          recording
                              ? Icons.stop_circle_rounded
                              : Icons.mic_none_rounded,
                          key: ValueKey<bool>(recording),
                          color: recording
                              ? YezorColors.danger
                              : YezorColors.textMuted,
                          size: 23,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: sending ? null : onSend,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: YezorColors.primary,
                shape: BoxShape.circle,
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: YezorColors.primary.withValues(alpha: 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: sending
                  ? const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: YezorColors.background,
                      ),
                    )
                  : const Icon(
                      Icons.arrow_upward_rounded,
                      color: YezorColors.background,
                      size: 24,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComposerAction extends StatelessWidget {
  const _ComposerAction({
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active
          ? YezorColors.primary.withValues(alpha: 0.10)
          : YezorColors.surface,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: YezorColors.border),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: YezorColors.primary, size: 25),
        ),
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
      leading: Icon(icon, color: YezorColors.primary),
      title: Text(
        title,
        style: const TextStyle(
          color: YezorColors.text,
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
          color: YezorColors.text,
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
                : const CircularProgressIndicator(color: YezorColors.primary),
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
