import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/yezor_theme.dart';

import '../../services/instant_chat_service.dart';
import '../../services/secure_instant_room_service.dart';

class InstantChatRoomScreen extends StatefulWidget {
  const InstantChatRoomScreen({
    super.key,
    required this.chatId,
    required this.otherUserId,
    required this.name,
    this.mode = 'text',
  });

  final String chatId;
  final String otherUserId;
  final String name;
  final String mode;

  @override
  State<InstantChatRoomScreen> createState() => _InstantChatRoomScreenState();
}

class _InstantChatRoomScreenState extends State<InstantChatRoomScreen> {
  static const Color danger = YezorColors.danger;

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  final _service = InstantChatService.instance;
  final _secureRoomService = SecureInstantRoomService();

  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  Timer? _typingTimer;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _roomSubscription;

  bool _chatEnded = false;
  bool _otherTyping = false;
  bool _loadingAction = false;
  bool _sending = false;

  String get _uid => _auth.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _validateRoomAndStart();
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _roomSubscription?.cancel();
    _updateTyping(false);
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _validateRoomAndStart() async {
    try {
      await _secureRoomService.requireActiveMembership(widget.chatId);

      if (!mounted) return;

      _listenToChat();
      await _markAsRead();
      await _markIncomingMessagesSeen();
    } catch (error) {
      if (!mounted) return;

      _showMessage(error.toString().replaceFirst('Exception: ', ''));

      Navigator.of(context).pop();
    }
  }

  void _listenToChat() {
    _roomSubscription = _db
        .collection('instantChats')
        .doc(widget.chatId)
        .snapshots()
        .listen((snapshot) {
          if (!snapshot.exists || !mounted) return;

          final data = snapshot.data() ?? {};
          final typing = data['typing'];

          setState(() {
            _chatEnded =
                data['status'] == 'ended' || data['status'] == 'blocked';
            _otherTyping = typing is Map && typing[widget.otherUserId] == true;
          });
        });
  }

  Future<void> _markAsRead() async {
    if (_uid.isEmpty) return;

    try {
      await _secureRoomService.markRoomRead(widget.chatId);
    } catch (_) {}
  }

  Future<void> _markIncomingMessagesSeen() async {
    if (_uid.isEmpty) return;

    try {
      await _secureRoomService.markIncomingMessagesSeen(widget.chatId);
    } catch (_) {}
  }

  Future<void> _updateTyping(bool isTyping) async {
    if (_uid.isEmpty || _chatEnded) return;

    try {
      await _secureRoomService.updateTyping(
        roomId: widget.chatId,
        isTyping: isTyping,
      );
    } catch (_) {}
  }

  void _handleTyping(String value) {
    _updateTyping(value.trim().isNotEmpty);

    _typingTimer?.cancel();

    _typingTimer = Timer(const Duration(milliseconds: 1500), () {
      _updateTyping(false);
    });
  }

  Future<void> _sendMessage() async {
    final rawMessage = _messageController.text;

    if (_uid.isEmpty || rawMessage.trim().isEmpty || _chatEnded || _sending) {
      return;
    }

    setState(() => _sending = true);

    try {
      await _secureRoomService.sendTextMessage(
        roomId: widget.chatId,
        receiverId: widget.otherUserId,
        rawMessage: rawMessage,
      );

      _messageController.clear();
      await _updateTyping(false);
    } catch (error) {
      final message = error.toString().replaceFirst('Exception: ', '');

      _showMessage(message);
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  Future<void> _endChat() async {
    final confirmed = await _confirmAction(
      title: 'End instant chat?',
      message: 'This will close this temporary chat.',
      actionText: 'End Chat',
      destructive: true,
    );

    if (confirmed != true) return;

    await _service.endChat(widget.chatId);

    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _reportUser() async {
    final confirmed = await _confirmAction(
      title: 'Report user?',
      message: 'This will report the user and end this chat.',
      actionText: 'Report',
      destructive: true,
    );

    if (confirmed != true) return;

    setState(() => _loadingAction = true);

    try {
      await _service.reportUser(
        chatId: widget.chatId,
        reportedUserId: widget.otherUserId,
      );

      if (!mounted) return;

      _showMessage('Reported. We will review this chat.');
      Navigator.of(context).pop();
    } catch (_) {
      _showMessage('Report failed.');
    } finally {
      if (mounted) setState(() => _loadingAction = false);
    }
  }

  Future<void> _blockUser() async {
    final confirmed = await _confirmAction(
      title: 'Block user?',
      message: 'You will no longer see this user.',
      actionText: 'Block',
      destructive: true,
    );

    if (confirmed != true) return;

    setState(() => _loadingAction = true);

    try {
      await _service.blockUser(
        chatId: widget.chatId,
        blockedUserId: widget.otherUserId,
      );

      if (!mounted) return;

      _showMessage('This user has been blocked.');
      Navigator.of(context).pop();
    } catch (_) {
      _showMessage('Block failed.');
    } finally {
      if (mounted) setState(() => _loadingAction = false);
    }
  }

  Future<void> _addAsMatch() async {
    setState(() => _loadingAction = true);

    try {
      final result = await _service.likeUser(widget.otherUserId);

      if (!mounted) return;

      if (result['matched'] == true) {
        _showMessage('Matched 🎉 You can now message each other normally.');
      } else {
        _showMessage('Liked. If they like you back, it becomes a match.');
      }
    } catch (_) {
      _showMessage('Match failed.');
    } finally {
      if (mounted) setState(() => _loadingAction = false);
    }
  }

  Future<bool?> _confirmAction({
    required String title,
    required String message,
    required String actionText,
    required bool destructive,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: YezorColors.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          title: Text(
            title,
            style: const TextStyle(
              color: YezorColors.textPrimary,
              fontWeight: FontWeight.w900,
            ),
          ),
          content: Text(
            message,
            style: const TextStyle(color: YezorColors.textMuted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: YezorColors.textMuted),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: destructive ? danger : YezorColors.primary,
              ),
              child: Text(actionText),
            ),
          ],
        );
      },
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: YezorColors.surface, content: Text(message)),
    );
  }

  String _timeText(dynamic value) {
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

  @override
  Widget build(BuildContext context) {
    final messagesStream = _db
        .collection('instantChats')
        .doc(widget.chatId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .snapshots();

    return Scaffold(
      backgroundColor: YezorColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              name: widget.name,
              chatEnded: _chatEnded,
              otherTyping: _otherTyping,
              onBack: () => Navigator.of(context).pop(),
              onEnd: _endChat,
            ),
            if (widget.mode == 'video')
              _VideoCallPreview(name: widget.name, onEnd: _endChat)
            else
              _ActionBar(
                loading: _loadingAction,
                onAddAsMatch: _addAsMatch,
                onReport: _reportUser,
                onBlock: _blockUser,
              ),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              decoration: BoxDecoration(
                color: YezorColors.primary.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: YezorColors.primary.withValues(alpha: 0.12),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    color: YezorColors.primary,
                    size: 17,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Temporary chat. Stay respectful and protect your privacy.',
                      style: TextStyle(
                        color: YezorColors.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: messagesStream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text(
                        'Could not load messages.',
                        style: TextStyle(color: YezorColors.textMuted),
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

                  final messages = snapshot.data!.docs;

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _markAsRead();
                    _markIncomingMessagesSeen();
                  });

                  if (messages.isEmpty) {
                    return const _EmptyMessages();
                  }

                  return ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index].data();
                      final isMine = message['senderId'] == _uid;

                      return _MessageBubble(
                        isMine: isMine,
                        text: message['text']?.toString() ?? '',
                        time: _timeText(message['createdAt']),
                        seen: message['seen'] == true,
                      );
                    },
                  );
                },
              ),
            ),
            if (_chatEnded)
              _EndedBox(onBack: () => Navigator.of(context).pop())
            else
              _InputBar(
                controller: _messageController,
                sending: _sending,
                onChanged: _handleTyping,
                onSend: _sendMessage,
              ),
          ],
        ),
      ),
    );
  }
}

class _VideoCallPreview extends StatelessWidget {
  const _VideoCallPreview({required this.name, required this.onEnd});

  final String name;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: YezorColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: YezorColors.border),
      ),
      child: Column(
        children: [
          Container(
            height: 220,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: YezorColors.textPrimary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Icon(
              Icons.videocam_rounded,
              color: YezorColors.primary,
              size: 64,
            ),
          ),
          const SizedBox(height: 12),
          Text('Video chat with $name', style: YezorText.sectionTitle),
          const SizedBox(height: 6),
          const Text(
            'Video call room is ready. Next step is connecting Agora live video engine.',
            textAlign: TextAlign.center,
            style: YezorText.muted,
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onEnd,
            icon: const Icon(Icons.call_end_rounded),
            label: const Text('End Video Chat'),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.chatEnded,
    required this.otherTyping,
    required this.onBack,
    required this.onEnd,
  });

  final String name;
  final bool chatEnded;
  final bool otherTyping;
  final VoidCallback onBack;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 14, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: YezorColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: YezorColors.textPrimary,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Instant Chat' : name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: YezorColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  chatEnded
                      ? 'Chat ended'
                      : otherTyping
                      ? 'Typing...'
                      : 'Instant chat',
                  style: TextStyle(
                    color: otherTyping
                        ? YezorColors.primary
                        : chatEnded
                        ? YezorColors.textMuted
                        : YezorColors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onEnd,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                border: Border.all(color: YezorColors.border),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'End',
                style: TextStyle(
                  color: YezorColors.textPrimary,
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

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.loading,
    required this.onAddAsMatch,
    required this.onReport,
    required this.onBlock,
  });

  final bool loading;
  final VoidCallback onAddAsMatch;
  final VoidCallback onReport;
  final VoidCallback onBlock;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: loading ? 0.55 : 1,
      child: IgnorePointer(
        ignoring: loading,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: YezorColors.surface,
            border: Border(bottom: BorderSide(color: YezorColors.border)),
          ),
          child: Row(
            children: [
              _ActionButton(
                label: 'Add as Match',
                color: YezorColors.primary,
                textColor: Colors.black,
                onTap: onAddAsMatch,
              ),
              const SizedBox(width: 8),
              _ActionButton(
                label: 'Report',
                color: Colors.transparent,
                textColor: Colors.white,
                borderColor: YezorColors.border,
                onTap: onReport,
              ),
              const SizedBox(width: 8),
              _ActionButton(
                label: 'Block',
                color: YezorColors.danger.withValues(alpha: 0.18),
                textColor: YezorColors.danger,
                onTap: onBlock,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.color,
    required this.textColor,
    required this.onTap,
    this.borderColor,
  });

  final String label;
  final Color color;
  final Color textColor;
  final Color? borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(14),
            border: borderColor == null
                ? null
                : Border.all(color: borderColor!),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.isMine,
    required this.text,
    required this.time,
    required this.seen,
  });

  final bool isMine;
  final String text;
  final String time;
  final bool seen;

  @override
  Widget build(BuildContext context) {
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
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              decoration: BoxDecoration(
                color: isMine ? YezorColors.primary : YezorColors.surface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(isMine ? 20 : 5),
                  bottomRight: Radius.circular(isMine ? 5 : 20),
                ),
                border: isMine ? null : Border.all(color: YezorColors.border),
              ),
              child: Text(
                text,
                style: TextStyle(
                  color: isMine ? Colors.white : YezorColors.textPrimary,
                  fontSize: 15,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isMine ? '$time  ${seen ? '✓✓ Seen' : '✓ Sent'}' : time,
              style: const TextStyle(
                color: YezorColors.textMuted,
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
    required this.onChanged,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: YezorColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              minLines: 1,
              maxLines: 5,
              style: const TextStyle(color: YezorColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Type a message...',
                hintStyle: const TextStyle(color: YezorColors.textMuted),
                filled: true,
                fillColor: YezorColors.surface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(color: YezorColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(color: YezorColors.primary),
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          GestureDetector(
            onTap: sending ? null : onSend,
            child: Container(
              width: 49,
              height: 49,
              decoration: const BoxDecoration(
                color: YezorColors.primary,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: sending
                  ? const SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.3,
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

class _EndedBox extends StatelessWidget {
  const _EndedBox({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: YezorColors.border)),
      ),
      child: Column(
        children: [
          const Text(
            'This instant chat has ended.',
            style: TextStyle(color: YezorColors.textMuted),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: onBack,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
              decoration: BoxDecoration(
                color: YezorColors.primary,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Text(
                'Back to live users',
                style: TextStyle(
                  color: Colors.black,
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

class _EmptyMessages extends StatelessWidget {
  const _EmptyMessages();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Start instant chat 👋',
            style: TextStyle(
              color: YezorColors.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Say hello and keep it respectful.',
            style: TextStyle(color: YezorColors.textMuted),
          ),
        ],
      ),
    );
  }
}
