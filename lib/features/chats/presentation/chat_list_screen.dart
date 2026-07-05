import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/zenya_theme.dart';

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
      backgroundColor: ZenyaColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              totalUnread: _totalUnread,
              onStartInstant: _openInstantChat,
            ),
            _StatsRow(
              matches: _matches.length,
              instant: _instantChats.length,
              unread: _totalUnread,
            ),
            _Tabs(
              activeTab: _activeTab,
              onChanged: (value) {
                setState(() => _activeTab = value);
              },
            ),
            _InstantButton(onTap: _openInstantChat),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: ZenyaColors.primary,
                      ),
                    )
                  : _matches.isEmpty && _instantChats.isEmpty
                  ? _EmptyChats(onExplore: _goDiscover)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 125),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (visibleMatches.isNotEmpty) ...[
                            _SectionHeader(
                              title: 'Matches',
                              count: visibleMatches.length,
                            ),
                            SizedBox(
                              height: 106,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: visibleMatches.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 14),
                                itemBuilder: (context, index) {
                                  final item =
                                      visibleMatches[index]
                                          as Map<String, dynamic>;

                                  return _MatchBubble(
                                    item: item,
                                    name: _getName(item),
                                    photo: _getPhoto(item),
                                    unread: _getUnreadCount(item),
                                    onTap: () => _openChat(item),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 8),
                            _SectionHeader(
                              title: 'Messages',
                              count: visibleMatches.length,
                            ),
                            ...visibleMatches.map((item) {
                              final chat = item as Map<String, dynamic>;

                              return _ChatCard(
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
                            _SectionHeader(
                              title: 'Instant Chats',
                              count: visibleInstant.length,
                            ),
                            ...visibleInstant.map((item) {
                              final chat = item as Map<String, dynamic>;

                              return _ChatCard(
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
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.totalUnread, required this.onStartInstant});

  final int totalUnread;
  final VoidCallback onStartInstant;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      child: Row(
        children: [
          const SizedBox(width: 38),
          Expanded(
            child: Column(
              children: [
                const Text(
                  'Chats',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  totalUnread > 0
                      ? '$totalUnread unread message${totalUnread > 1 ? 's' : ''}'
                      : 'Messages and instant chats',
                  style: const TextStyle(
                    color: ZenyaColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onStartInstant,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: ZenyaColors.surface,
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: ZenyaColors.border),
              ),
              child: const Center(
                child: Text(
                  '＋',
                  style: TextStyle(
                    color: ZenyaColors.primary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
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

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.matches,
    required this.instant,
    required this.unread,
  });

  final int matches;
  final int instant;
  final int unread;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          _StatCard(number: matches, label: 'Matches'),
          const SizedBox(width: 10),
          _StatCard(number: instant, label: 'Instant'),
          const SizedBox(width: 10),
          _StatCard(number: unread, label: 'Unread'),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.number, required this.label});

  final int number;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: ZenyaColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: ZenyaColors.border),
        ),
        child: Column(
          children: [
            Text(
              number.toString(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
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

class _Tabs extends StatelessWidget {
  const _Tabs({required this.activeTab, required this.onChanged});

  final String activeTab;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 10, 18, 10),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: ZenyaColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ZenyaColors.border),
      ),
      child: Row(
        children: [
          _TabButton(
            label: 'All',
            value: 'all',
            activeTab: activeTab,
            onChanged: onChanged,
          ),
          _TabButton(
            label: 'Matches',
            value: 'matches',
            activeTab: activeTab,
            onChanged: onChanged,
          ),
          _TabButton(
            label: 'Instant',
            value: 'instant',
            activeTab: activeTab,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.value,
    required this.activeTab,
    required this.onChanged,
  });

  final String label;
  final String value;
  final String activeTab;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = value == activeTab;

    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? ZenyaColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.black : ZenyaColors.textMuted,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class _InstantButton extends StatelessWidget {
  const _InstantButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(18, 0, 18, 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: ZenyaColors.primarySoft,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: ZenyaColors.primary),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Start Instant Chat',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Find someone online right now',
                    style: TextStyle(
                      color: ZenyaColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                color: ZenyaColors.primary,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Text('⚡', style: TextStyle(fontSize: 21)),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Text(
            count.toString(),
            style: const TextStyle(
              color: ZenyaColors.primary,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchBubble extends StatelessWidget {
  const _MatchBubble({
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
    final isOnline = item['isOnline'] == true || item['online'] == true;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 74,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                _Avatar(photo: photo, name: name, size: 68, radius: 22),
                if (isOnline)
                  Positioned(
                    right: -1,
                    bottom: -1,
                    child: _OnlineDot(borderColor: ZenyaColors.background),
                  ),
                if (unread > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: _UnreadBadge(unread: unread, small: true),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              name,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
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

class _ChatCard extends StatelessWidget {
  const _ChatCard({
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
    final isOnline = item['isOnline'] == true || item['online'] == true;
    final lastMessage =
        item['lastMessage']?.toString().trim().isNotEmpty == true
        ? item['lastMessage'].toString()
        : 'Start a conversation';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: ZenyaColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: ZenyaColors.border),
        ),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                _Avatar(photo: photo, name: name, size: 58, radius: 18),
                if (isOnline)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: _OnlineDot(borderColor: ZenyaColors.surface),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (instant) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: ZenyaColors.primary.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: ZenyaColors.primary),
                          ),
                          child: const Text(
                            'Instant',
                            style: TextStyle(
                              color: ZenyaColors.primary,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    typing ? 'Typing...' : lastMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: typing
                          ? ZenyaColors.primary
                          : unread > 0
                          ? Colors.white
                          : ZenyaColors.textMuted,
                      fontSize: 12,
                      fontWeight: unread > 0 || typing
                          ? FontWeight.w900
                          : FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 50,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    time,
                    style: const TextStyle(
                      color: ZenyaColors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  unread > 0
                      ? _UnreadBadge(unread: unread)
                      : const SizedBox(width: 24, height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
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
        name.isEmpty ? 'U' : name[0].toUpperCase(),
        style: const TextStyle(
          color: ZenyaColors.primary,
          fontSize: 25,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _OnlineDot extends StatelessWidget {
  const _OnlineDot({required this.borderColor});

  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: ZenyaColors.success,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 2),
      ),
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.unread, this.small = false});

  final int unread;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        minWidth: small ? 20 : 24,
        minHeight: small ? 20 : 24,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: ZenyaColors.primary,
        borderRadius: BorderRadius.circular(99),
      ),
      alignment: Alignment.center,
      child: Text(
        unread.toString(),
        style: TextStyle(
          color: Colors.black,
          fontSize: small ? 10 : 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _EmptyChats extends StatelessWidget {
  const _EmptyChats({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(34, 40, 34, 115),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                color: ZenyaColors.primarySoft,
                shape: BoxShape.circle,
                border: Border.all(color: ZenyaColors.primary),
              ),
              alignment: Alignment.center,
              child: const Text('💬', style: TextStyle(fontSize: 42)),
            ),
            const SizedBox(height: 22),
            const Text(
              'No chats yet',
              style: TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Match with someone or start Instant Chat to begin a conversation.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ZenyaColors.textMuted,
                height: 1.5,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: onExplore,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: ZenyaColors.primary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Text(
                  'Go to Discover',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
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
