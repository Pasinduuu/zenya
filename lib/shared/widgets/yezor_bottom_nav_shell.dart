import 'package:flutter/material.dart';

import '../../core/theme/yezor_theme.dart';
import '../../features/chats/presentation/chat_list_screen.dart';
import '../../features/discover/presentation/discover_screen.dart';
import '../../features/likes/presentation/likes_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/wall/presentation/wall_screen.dart';

class YezorBottomNavShell extends StatefulWidget {
  const YezorBottomNavShell({super.key});

  @override
  State<YezorBottomNavShell> createState() => _YezorBottomNavShellState();
}

class _YezorBottomNavShellState extends State<YezorBottomNavShell> {
  int _index = 0;

  final _pages = const [
    WallScreen(),
    DiscoverScreen(),
    LikesScreen(),
    ChatListScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: YezorColors.surface,
          border: Border(top: BorderSide(color: YezorColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (value) {
            setState(() => _index = value);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_fire_department_rounded),
              label: 'Discover',
            ),
            NavigationDestination(
              icon: Icon(Icons.favorite_rounded),
              label: 'Likes',
            ),
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_rounded),
              label: 'Chats',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_rounded),
              label: 'Me',
            ),
          ],
        ),
      ),
    );
  }
}
