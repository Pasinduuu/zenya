import 'package:flutter/material.dart';

import '../../core/theme/zenya_theme.dart';
import '../../features/chats/presentation/chat_list_screen.dart';
import '../../features/discover/presentation/discover_screen.dart';
import '../../features/likes/presentation/likes_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/wall/presentation/wall_screen.dart';

class ZenyaBottomNavShell extends StatefulWidget {
  const ZenyaBottomNavShell({super.key});

  @override
  State<ZenyaBottomNavShell> createState() => _ZenyaBottomNavShellState();
}

class _ZenyaBottomNavShellState extends State<ZenyaBottomNavShell> {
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
          color: ZenyaColors.surface,
          border: Border(top: BorderSide(color: ZenyaColors.border)),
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
