import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/yezor_theme.dart';
import '../data/notification_repository.dart';
import '../data/yezor_notification.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final NotificationRepository _repository = NotificationRepository();

  Future<void> _openNotification(YezorNotification notification) async {
    await _repository.markAsRead(notification.id);

    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            notification.entityId.isEmpty
                ? notification.title
                : 'Opening ${notification.entityType}...',
          ),
        ),
      );
  }

  IconData _iconFor(String type) {
    if (type.contains('message') || type.contains('chat')) {
      return Icons.chat_bubble_rounded;
    }

    if (type.contains('match')) {
      return Icons.favorite_rounded;
    }

    if (type.contains('like') || type.contains('super_like')) {
      return Icons.favorite_border_rounded;
    }

    if (type.contains('comment') || type.contains('reply')) {
      return Icons.mode_comment_rounded;
    }

    if (type.contains('share')) {
      return Icons.ios_share_rounded;
    }

    if (type.contains('view')) {
      return Icons.visibility_rounded;
    }

    if (type.contains('verification')) {
      return Icons.verified_user_rounded;
    }

    if (type.contains('premium') || type.contains('subscription')) {
      return Icons.workspace_premium_rounded;
    }

    if (type.contains('call')) {
      return Icons.videocam_rounded;
    }

    if (type.contains('safety') ||
        type.contains('report') ||
        type.contains('warning')) {
      return Icons.shield_rounded;
    }

    return Icons.notifications_rounded;
  }

  String _relativeTime(DateTime? date) {
    if (date == null) return 'Just now';

    final difference = DateTime.now().difference(date);

    if (difference.inMinutes < 1) return 'Just now';

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m';
    }

    if (difference.inHours < 24) {
      return '${difference.inHours}h';
    }

    if (difference.inDays < 7) {
      return '${difference.inDays}d';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YezorColors.background,
      appBar: AppBar(
        title: const Text(
          'Notifications',
          style: TextStyle(
            color: YezorColors.text,
            fontWeight: FontWeight.w900,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _repository.markAllAsRead,
            child: const Text('Read all'),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'test') {
                _repository.createTestNotification();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem<String>(
                value: 'test',
                child: Text('Create test notification'),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _repository.notificationsStream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text(
                'Notifications could not be loaded.',
                style: TextStyle(
                  color: YezorColors.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: YezorColors.primary),
            );
          }

          final notifications = snapshot.data!.docs
              .map(YezorNotification.fromDocument)
              .toList();

          if (notifications.isEmpty) {
            return const _EmptyNotifications();
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 110),
            itemCount: notifications.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final notification = notifications[index];

              return Dismissible(
                key: ValueKey(notification.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  decoration: BoxDecoration(
                    color: YezorColors.danger,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.white,
                  ),
                ),
                onDismissed: (_) {
                  _repository.deleteNotification(notification.id);
                },
                child: Material(
                  color: notification.isRead
                      ? YezorColors.surface
                      : YezorColors.primarySoft,
                  borderRadius: BorderRadius.circular(22),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => _openNotification(notification),
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _NotificationAvatar(
                            photoUrl: notification.actorPhotoUrl,
                            icon: _iconFor(notification.type),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  notification.title.isEmpty
                                      ? 'Yezor'
                                      : notification.title,
                                  style: const TextStyle(
                                    color: YezorColors.text,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                if (notification.body.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(
                                    notification.body,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: YezorColors.textSecondary,
                                      fontSize: 14,
                                      height: 1.35,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  _relativeTime(notification.createdAt),
                                  style: const TextStyle(
                                    color: YezorColors.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!notification.isRead)
                            Container(
                              width: 10,
                              height: 10,
                              margin: const EdgeInsets.only(top: 5, left: 8),
                              decoration: const BoxDecoration(
                                color: YezorColors.primary,
                                shape: BoxShape.circle,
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
      ),
    );
  }
}

class _NotificationAvatar extends StatelessWidget {
  const _NotificationAvatar({required this.photoUrl, required this.icon});

  final String photoUrl;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: 27,
          backgroundColor: YezorColors.surfaceSoft,
          backgroundImage: photoUrl.isEmpty ? null : NetworkImage(photoUrl),
          child: photoUrl.isEmpty
              ? const Icon(Icons.person_rounded, color: YezorColors.textMuted)
              : null,
        ),
        Positioned(
          right: -3,
          bottom: -3,
          child: Container(
            width: 25,
            height: 25,
            decoration: const BoxDecoration(
              color: YezorColors.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 14),
          ),
        ),
      ],
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(
                color: YezorColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: YezorColors.primary,
                size: 42,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'No notifications yet',
              style: TextStyle(
                color: YezorColors.text,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Likes, matches, messages and updates will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: YezorColors.textMuted,
                fontSize: 14,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
