import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/zenya_theme.dart';

import '../../services/instant_chat_service.dart';
import 'instant_chat_room_screen.dart';

class InstantChatUsersScreen extends StatefulWidget {
  const InstantChatUsersScreen({
    super.key,
    required this.selectedGenders,
    required this.selectedDesires,
    required this.selectedLookingFor,
    required this.country,
    required this.city,
    required this.ageMin,
    required this.ageMax,
  });

  final List<String> selectedGenders;
  final List<String> selectedDesires;
  final List<String> selectedLookingFor;
  final String country;
  final String city;
  final int ageMin;
  final int ageMax;

  @override
  State<InstantChatUsersScreen> createState() => _InstantChatUsersScreenState();
}

class _InstantChatUsersScreenState extends State<InstantChatUsersScreen>
    with SingleTickerProviderStateMixin {
  static const background = ZenyaColors.background;
  static const surface = ZenyaColors.surface;
  static const card = ZenyaColors.cardStrong;
  static const border = ZenyaColors.border;
  static const primary = ZenyaColors.primary;
  static const muted = ZenyaColors.textMuted;

  final InstantChatService _service = InstantChatService();

  Timer? _searchTimer;
  Timer? _heartbeatTimer;
  StreamSubscription<InstantChatMatch?>? _matchSubscription;

  late final AnimationController _animationController;

  bool _starting = true;
  bool _navigating = false;
  String _status = 'Joining live chat...';

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _startSearching();
  }

  Future<void> _startSearching() async {
    setState(() {
      _starting = true;
      _status = 'Joining live chat...';
    });

    try {
      await _service.joinQueue(
        selectedGenders: widget.selectedGenders,
        selectedDesires: widget.selectedDesires,
        selectedLookingFor: widget.selectedLookingFor,
        country: widget.country,
        city: widget.city,
        ageMin: widget.ageMin,
        ageMax: widget.ageMax,
      );

      if (!mounted) return;

      setState(() {
        _starting = false;
        _status = 'Looking for someone live...';
      });

      await _matchSubscription?.cancel();

      _matchSubscription = _service.watchMatch().listen((match) {
        if (match != null) {
          _openMatchedChat(match);
        }
      });

      _searchTimer?.cancel();

      _searchTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _runMatchSearch(),
      );

      _heartbeatTimer?.cancel();

      _heartbeatTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _service.heartbeat(),
      );

      await _runMatchSearch();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _starting = false;
        _status = 'Could not start live chat';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString()), backgroundColor: surface),
      );
    }
  }

  Future<void> _runMatchSearch() async {
    if (_navigating) return;

    final match = await _service.findMatch();

    if (match != null) {
      await _openMatchedChat(match);
    }
  }

  Future<void> _openMatchedChat(InstantChatMatch match) async {
    if (_navigating || !mounted) return;

    _navigating = true;
    _searchTimer?.cancel();

    setState(() {
      _status = 'Match found!';
    });

    await Future<void>.delayed(const Duration(milliseconds: 600));

    if (!mounted) return;

    final shouldSearchAgain = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => InstantChatRoomScreen(
          chatId: match.sessionId,
          otherUserId: match.otherUserId,
          name: match.otherUserName,
        ),
      ),
    );

    if (!mounted) return;

    _navigating = false;

    if (shouldSearchAgain == true) {
      setState(() {
        _status = 'Looking for someone new...';
      });

      _searchTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _runMatchSearch(),
      );

      await _runMatchSearch();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _cancelSearch() async {
    _searchTimer?.cancel();
    _heartbeatTimer?.cancel();
    await _matchSubscription?.cancel();

    await _service.leaveQueue();

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _heartbeatTimer?.cancel();
    _matchSubscription?.cancel();
    _animationController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _cancelSearch();
        }
      },
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Finding your chat',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 27,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _cancelSearch,
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Zenya is checking active live users against your selected preferences.',
                  style: TextStyle(color: muted, height: 1.5),
                ),
                const Spacer(),
                AnimatedBuilder(
                  animation: _animationController,
                  builder: (context, child) {
                    return Transform.rotate(
                      angle: _animationController.value * 6.283185307179586,
                      child: child,
                    );
                  },
                  child: Container(
                    width: 154,
                    height: 154,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: primary, width: 4),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.favorite_rounded,
                        color: primary,
                        size: 55,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 40),
                Text(
                  _status,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _starting
                      ? 'Preparing your live profile'
                      : 'Stay here while we find another active user',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted, height: 1.5),
                ),
                const Spacer(),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Searching with',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _FilterLine(
                        label: 'Gender',
                        value: widget.selectedGenders.isEmpty
                            ? 'Any'
                            : widget.selectedGenders.join(', '),
                      ),
                      _FilterLine(
                        label: 'Desires',
                        value: widget.selectedDesires.isEmpty
                            ? 'Any'
                            : widget.selectedDesires.join(', '),
                      ),
                      _FilterLine(
                        label: 'Looking for',
                        value: widget.selectedLookingFor.isEmpty
                            ? 'Any'
                            : widget.selectedLookingFor.join(', '),
                      ),
                      _FilterLine(
                        label: 'Location',
                        value: widget.city.isEmpty
                            ? widget.country
                            : '${widget.city}, ${widget.country}',
                      ),
                      _FilterLine(
                        label: 'Age',
                        value: '${widget.ageMin} - ${widget.ageMax}',
                      ),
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

class _FilterLine extends StatelessWidget {
  const _FilterLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: ZenyaColors.textMuted,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
