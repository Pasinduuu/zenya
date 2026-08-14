import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/yezor_theme.dart';
import '../../../shared/ui/yezor_components.dart';

import '../../instant_chat/presentation/screens/instant_chat_room_screen.dart';
import '../../instant_chat/presentation/screens/instant_chat_screen.dart';
import 'chat_room_screen.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _chatSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _instantSub;

  final List<Map<String, dynamic>> _matches = [];
  final List<Map<String, dynamic>> _instantChats = [];

  bool _loading = true;
  String _activeTab = 'all';

  @override
  void initState() {
    super.initState();
    _loadRealtimeMatches();
    _loadRealtimeInstantChats();
  }

  @override
  void dispose() {
    _chatSub?.cancel();
    _instantSub?.cancel();
    super.dispose();
  }

  int get _totalUnread {
    return [
      ..._matches,
      ..._instantChats,
    ].fold<int>(0, (total, chat) => total + _getUnreadCount(chat));
  }

  void _loadRealtimeMatches() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    final query = _db.collection('chats').where('users', arrayContains: uid);

    _chatSub = query.snapshots().listen((snapshot) async {
      final loaded = <Map<String, dynamic>>[];

      for (final chatDoc in snapshot.docs) {
        final chatData = chatDoc.data();
        final users = chatData['users'];

        if (users is! List) continue;

        final otherUserId = users.firstWhere(
          (id) => id != uid,
          orElse: () => '',
        );

        if (otherUserId.toString().isEmpty) continue;

        final userSnap = await _db
            .collection('users')
            .doc(otherUserId.toString())
            .get();

        if (!userSnap.exists) continue;

        loaded.add({
          'chatId': chatDoc.id,
          'userId': otherUserId,
          ...?userSnap.data(),
          'lastMessage': chatData['lastMessage'] ?? '',
          'lastMessageAt': chatData['lastMessageAt'],
          'unreadCounts': chatData['unreadCounts'] ?? {},
          'typing': chatData['typing'] ?? {},
        });
      }

      loaded.sort((a, b) {
        final aTime = _timestampSeconds(a['lastMessageAt']);
        final bTime = _timestampSeconds(b['lastMessageAt']);
        return bTime.compareTo(aTime);
      });

      if (!mounted) return;

      setState(() {
        _matches
          ..clear()
          ..addAll(loaded);
        _loading = false;
      });
    });
  }

  void _loadRealtimeInstantChats() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    final query = _db
        .collection('instantChats')
        .where('users', arrayContains: uid);

    _instantSub = query.snapshots().listen((snapshot) async {
      final loaded = <Map<String, dynamic>>[];

      for (final chatDoc in snapshot.docs) {
        final chatData = chatDoc.data();

        if (chatData['status'] == 'ended') continue;
        if (chatData['status'] == 'blocked') continue;

        final users = chatData['users'];
        if (users is! List) continue;

        final otherUserId = users.firstWhere(
          (id) => id != uid,
          orElse: () => '',
        );

        if (otherUserId.toString().isEmpty) continue;

        final instantSnap = await _db
            .collection('instantChatUsers')
            .doc(otherUserId.toString())
            .get();

        final normalSnap = await _db
            .collection('users')
            .doc(otherUserId.toString())
            .get();

        final otherUser = instantSnap.exists
            ? instantSnap.data()
            : normalSnap.exists
            ? normalSnap.data()
            : <String, dynamic>{};

        loaded.add({
          'chatId': chatDoc.id,
          'userId': otherUserId,
          ...?otherUser,
          'lastMessage': chatData['lastMessage'] ?? '',
          'lastMessageAt': chatData['lastMessageAt'],
          'unreadCounts': chatData['unreadCounts'] ?? {},
          'typing': chatData['typing'] ?? {},
          'status': chatData['status'] ?? 'active',
        });
      }

      loaded.sort((a, b) {
        final aTime = _timestampSeconds(a['lastMessageAt']);
        final bTime = _timestampSeconds(b['lastMessageAt']);
        return bTime.compareTo(aTime);
      });

      if (!mounted) return;

      setState(() {
        _instantChats
          ..clear()
          ..addAll(loaded);
        _loading = false;
      });
    });
  }

  int _timestampSeconds(dynamic timestamp) {
    if (timestamp is Timestamp) return timestamp.seconds;
    return 0;
  }

  String _getPhoto(Map<String, dynamic> user) {
    final photoUrl = user['photoUrl'];
    final mainPhotoUrl = user['mainPhotoUrl'];
    final photos = user['photos'];

    if (photoUrl is String && photoUrl.isNotEmpty) return photoUrl;
    if (mainPhotoUrl is String && mainPhotoUrl.isNotEmpty) return mainPhotoUrl;

    if (photos is List && photos.isNotEmpty) {
      final first = photos.first;

      if (first is String) return first;

      if (first is Map && first['photoUrl'] is String) {
        return first['photoUrl'] as String;
      }
    }

    return '';
  }

  String _getName(Map<String, dynamic> user) {
    return user['displayName']?.toString().trim().isNotEmpty == true
        ? user['displayName'].toString()
        : user['firstName']?.toString().trim().isNotEmpty == true
        ? user['firstName'].toString()
        : 'User';
  }

  int _getUnreadCount(Map<String, dynamic> chat) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return 0;

    final unreadCounts = chat['unreadCounts'];

    if (unreadCounts is Map && unreadCounts[uid] is num) {
      return (unreadCounts[uid] as num).toInt();
    }

    return 0;
  }

  bool _isTyping(Map<String, dynamic> chat) {
    final otherUserId = chat['userId'];
    final typing = chat['typing'];

    if (typing is Map) {
      return typing[otherUserId] == true;
    }

    return false;
  }

  String _timeText(dynamic timestamp) {
    if (timestamp is! Timestamp) return '';

    final diff = DateTime.now().difference(timestamp.toDate());

    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    return '${diff.inDays}d';
  }

  void _openInstantChat() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const InstantChatScreen()));
  }

  void _openChat(Map<String, dynamic> item, {bool instant = false}) {
    if (instant) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InstantChatRoomScreen(
            chatId: item['chatId'].toString(),
            otherUserId: item['userId'].toString(),
            name: _getName(item),
          ),
        ),
      );

      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          chatId: item['chatId'].toString(),
          otherUserId: item['userId'].toString(),
          name: _getName(item),
        ),
      ),
    );
  }

  void _goDiscover() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Discover screen coming next')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleMatches = _activeTab == 'instant' ? [] : _matches;
    final visibleInstant = _activeTab == 'matches' ? [] : _instantChats;

    return Scaffold(
      backgroundColor: YezorColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              child: YezorHeader(
                title: 'Chats',
                subtitle: _totalUnread > 0
                    ? '$_totalUnread unread message${_totalUnread == 1 ? '' : 's'} waiting for you.'
                    : 'Your conversations and new connections.',
                trailing: YezorIconButton(
                  icon: Icons.add_comment_rounded,
                  onTap: _openInstantChat,
                ),
              ),
            ),
            const SizedBox(height: 18),
            _ModernChatTabs(
              activeTab: _activeTab,
              matches: _matches.length,
              instant: _instantChats.length,
              onChanged: (value) {
                setState(() => _activeTab = value);
              },
            ),
            const SizedBox(height: 14),
            _ModernInstantCard(onTap: _openInstantChat),
            const SizedBox(height: 6),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: YezorColors.primary,
                      ),
                    )
                  : _matches.isEmpty && _instantChats.isEmpty
                  ? _ModernEmptyChats(
                      onExplore: _goDiscover,
                      onInstant: _openInstantChat,
                    )
                  : RefreshIndicator(
                      color: YezorColors.primary,
                      onRefresh: () async {
                        await Future<void>.delayed(
                          const Duration(milliseconds: 450),
                        );
                      },
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 125),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (visibleMatches.isNotEmpty) ...[
                              _ModernSectionHeader(
                                title: 'Recent matches',
                                count: visibleMatches.length,
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                height: 104,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: visibleMatches.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 14),
                                  itemBuilder: (context, index) {
                                    final item =
                                        visibleMatches[index]
                                            as Map<String, dynamic>;

                                    return _ModernMatchBubble(
                                      item: item,
                                      name: _getName(item),
                                      photo: _getPhoto(item),
                                      unread: _getUnreadCount(item),
                                      onTap: () => _openChat(item),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 18),
                              _ModernSectionHeader(
                                title: 'Messages',
                                count: visibleMatches.length,
                              ),
                              const SizedBox(height: 12),
                              ...visibleMatches.map((item) {
                                final chat = item as Map<String, dynamic>;

                                return _ModernChatCard(
                                  item: chat,
                                  name: _getName(chat),
                                  photo: _getPhoto(chat),
                                  unread: _getUnreadCount(chat),
                                  typing: _isTyping(chat),
                                  time: _timeText(chat['lastMessageAt']),
                                  instant: false,
                                  onTap: () => _openChat(chat),
                                );
                              }),
                            ],
                            if (visibleInstant.isNotEmpty) ...[
                              if (visibleMatches.isNotEmpty)
                                const SizedBox(height: 14),
                              _ModernSectionHeader(
                                title: 'Instant chats',
                                count: visibleInstant.length,
                              ),
                              const SizedBox(height: 12),
                              ...visibleInstant.map((item) {
                                final chat = item as Map<String, dynamic>;

                                return _ModernChatCard(
                                  item: chat,
                                  name: _getName(chat),
                                  photo: _getPhoto(chat),
                                  unread: _getUnreadCount(chat),
                                  typing: _isTyping(chat),
                                  time: _timeText(chat['lastMessageAt']),
                                  instant: true,
                                  onTap: () => _openChat(chat, instant: true),
                                );
                              }),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModernChatTabs extends StatelessWidget {
  const _ModernChatTabs({
    required this.activeTab,
    required this.matches,
    required this.instant,
    required this.onChanged,
  });

  final String activeTab;
  final int matches;
  final int instant;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: YezorColors.surfaceElevated,
        borderRadius: BorderRadius.circular(YezorRadius.lg),
        border: Border.all(color: YezorColors.border),
      ),
      child: Row(
        children: [
          _ModernTabButton(
            label: 'All',
            value: 'all',
            activeTab: activeTab,
            onChanged: onChanged,
          ),
          _ModernTabButton(
            label: 'Matches',
            value: 'matches',
            count: matches,
            activeTab: activeTab,
            onChanged: onChanged,
          ),
          _ModernTabButton(
            label: 'Instant',
            value: 'instant',
            count: instant,
            activeTab: activeTab,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _ModernTabButton extends StatelessWidget {
  const _ModernTabButton({
    required this.label,
    required this.value,
    required this.activeTab,
    required this.onChanged,
    this.count,
  });

  final String label;
  final String value;
  final String activeTab;
  final int? count;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = activeTab == value;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          height: 44,
          decoration: BoxDecoration(
            gradient: active ? YezorColors.primaryGradient : null,
            color: active ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(YezorRadius.md),
            boxShadow: active ? YezorShadows.soft : null,
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                style: TextStyle(
                  color: active ? Colors.white : YezorColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
                child: Text(label),
              ),
              if (count != null && count! > 0) ...[
                const SizedBox(width: 6),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  constraints: const BoxConstraints(
                    minWidth: 20,
                    minHeight: 20,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: active
                        ? Colors.white.withValues(alpha: 0.22)
                        : YezorColors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(YezorRadius.pill),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    count.toString(),
                    style: TextStyle(
                      color: active ? Colors.white : YezorColors.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModernInstantCard extends StatelessWidget {
  const _ModernInstantCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: YezorColors.primaryGradient,
            borderRadius: BorderRadius.circular(YezorRadius.xl),
            boxShadow: YezorShadows.glow,
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.20),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: Colors.white,
                  size: 29,
                ),
              ),
              const SizedBox(width: 15),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Start Instant Chat',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Meet someone online right now.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: YezorShadows.soft,
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: YezorColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModernSectionHeader extends StatelessWidget {
  const _ModernSectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(title, style: YezorText.sectionTitle)),
        Container(
          constraints: const BoxConstraints(minWidth: 30),
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: YezorColors.primary.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(YezorRadius.pill),
          ),
          alignment: Alignment.center,
          child: Text(
            count.toString(),
            style: const TextStyle(
              color: YezorColors.primary,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }
}

class _ModernMatchBubble extends StatelessWidget {
  const _ModernMatchBubble({
    required this.item,
    required this.name,
    required this.photo,
    required this.unread,
    required this.onTap,
  });

  final Map<String, dynamic> item;
  final String name;
  final String photo;
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final online = item['isOnline'] == true || item['online'] == true;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 70,
                  height: 70,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    gradient: unread > 0 ? YezorColors.primaryGradient : null,
                    color: unread > 0 ? null : YezorColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(25),
                    border: unread > 0
                        ? null
                        : Border.all(color: YezorColors.border),
                  ),
                  child: _ModernAvatar(
                    photo: photo,
                    name: name,
                    size: 64,
                    radius: 21,
                  ),
                ),
                if (online)
                  const Positioned(
                    right: -1,
                    bottom: -1,
                    child: _ModernOnlineDot(),
                  ),
                if (unread > 0)
                  Positioned(
                    right: -5,
                    top: -5,
                    child: _ModernUnreadBadge(unread: unread, small: true),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: YezorColors.text,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModernChatCard extends StatelessWidget {
  const _ModernChatCard({
    required this.item,
    required this.name,
    required this.photo,
    required this.unread,
    required this.typing,
    required this.time,
    required this.instant,
    required this.onTap,
  });

  final Map<String, dynamic> item;
  final String name;
  final String photo;
  final int unread;
  final bool typing;
  final String time;
  final bool instant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final online = item['isOnline'] == true || item['online'] == true;

    final lastMessage =
        item['lastMessage']?.toString().trim().isNotEmpty == true
        ? item['lastMessage'].toString()
        : 'Start a conversation';

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(YezorRadius.xl),
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: YezorColors.surface,
              borderRadius: BorderRadius.circular(YezorRadius.xl),
              border: Border.all(
                color: unread > 0
                    ? YezorColors.primary.withValues(alpha: 0.24)
                    : YezorColors.border,
              ),
              boxShadow: YezorShadows.card,
            ),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _ModernAvatar(
                      photo: photo,
                      name: name,
                      size: 60,
                      radius: 20,
                    ),
                    if (online)
                      const Positioned(
                        right: -2,
                        bottom: -2,
                        child: _ModernOnlineDot(),
                      ),
                  ],
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: YezorColors.text,
                                fontSize: 15,
                                fontWeight: unread > 0
                                    ? FontWeight.w900
                                    : FontWeight.w800,
                              ),
                            ),
                          ),
                          if (instant) ...[
                            const SizedBox(width: 7),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: YezorColors.primary.withValues(
                                  alpha: 0.09,
                                ),
                                borderRadius: BorderRadius.circular(
                                  YezorRadius.pill,
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.bolt_rounded,
                                    color: YezorColors.primary,
                                    size: 12,
                                  ),
                                  SizedBox(width: 2),
                                  Text(
                                    'Instant',
                                    style: TextStyle(
                                      color: YezorColors.primary,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          typing ? 'Typing...' : lastMessage,
                          key: ValueKey('$typing-$lastMessage'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: typing
                                ? YezorColors.primary
                                : unread > 0
                                ? YezorColors.text
                                : YezorColors.textMuted,
                            fontSize: 12,
                            fontWeight: typing || unread > 0
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 52,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        time,
                        style: TextStyle(
                          color: unread > 0
                              ? YezorColors.primary
                              : YezorColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (unread > 0)
                        _ModernUnreadBadge(unread: unread)
                      else
                        const SizedBox(width: 24, height: 24),
                    ],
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

class _ModernAvatar extends StatelessWidget {
  const _ModernAvatar({
    required this.photo,
    required this.name,
    required this.size,
    required this.radius,
  });

  final String photo;
  final String name;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (photo.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.network(
          photo,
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
    final initial = name.trim().isEmpty ? 'Z' : name.trim()[0].toUpperCase();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: YezorColors.softGradient,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: YezorColors.primary,
          fontSize: size * 0.38,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _ModernOnlineDot extends StatelessWidget {
  const _ModernOnlineDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 15,
      height: 15,
      decoration: BoxDecoration(
        color: YezorColors.success,
        shape: BoxShape.circle,
        border: Border.all(color: YezorColors.surface, width: 3),
        boxShadow: YezorShadows.soft,
      ),
    );
  }
}

class _ModernUnreadBadge extends StatelessWidget {
  const _ModernUnreadBadge({required this.unread, this.small = false});

  final int unread;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        minWidth: small ? 21.0 : 25.0,
        minHeight: small ? 21.0 : 25.0,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        gradient: YezorColors.primaryGradient,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        unread > 99 ? '99+' : unread.toString(),
        style: TextStyle(
          color: Colors.white,
          fontSize: small ? 9 : 11,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _ModernEmptyChats extends StatelessWidget {
  const _ModernEmptyChats({required this.onExplore, required this.onInstant});

  final VoidCallback onExplore;
  final VoidCallback onInstant;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 48, 28, 130),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        YezorColors.primary.withValues(alpha: 0.16),
                        YezorColors.primary.withValues(alpha: 0.04),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                Container(
                  width: 108,
                  height: 108,
                  decoration: BoxDecoration(
                    color: YezorColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: YezorColors.border),
                    boxShadow: YezorShadows.card,
                  ),
                  child: const Icon(
                    Icons.forum_rounded,
                    color: YezorColors.primary,
                    size: 48,
                  ),
                ),
                const Positioned(
                  top: 23,
                  right: 24,
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: YezorColors.secondary,
                    size: 19,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Text(
              'Your chats start here',
              textAlign: TextAlign.center,
              style: YezorText.pageTitle,
            ),
            const SizedBox(height: 10),
            const Text(
              'Find a spark, make a match, or jump into an instant conversation.',
              textAlign: TextAlign.center,
              style: YezorText.muted,
            ),
            const SizedBox(height: 28),
            YezorGradientButton(
              label: 'Start Instant Chat',
              icon: Icons.bolt_rounded,
              onTap: onInstant,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: onExplore,
                icon: const Icon(
                  Icons.auto_awesome_outlined,
                  color: YezorColors.primary,
                ),
                label: const Text(
                  'Explore Discover',
                  style: TextStyle(
                    color: YezorColors.primary,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
