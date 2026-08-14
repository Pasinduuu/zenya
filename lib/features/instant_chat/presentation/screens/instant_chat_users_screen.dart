import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/yezor_theme.dart';

import '../../services/instant_chat_service.dart';
import '../../services/cloud_instant_chat_service.dart';
import 'instant_chat_room_screen.dart';
import 'instant_video_call_screen.dart';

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
    required this.mode,
  });

  final List<String> selectedGenders;
  final List<String> selectedDesires;
  final List<String> selectedLookingFor;
  final String country;
  final String city;
  final int ageMin;
  final int ageMax;
  final String mode;

  @override
  State<InstantChatUsersScreen> createState() => _InstantChatUsersScreenState();
}

class _InstantChatUsersScreenState extends State<InstantChatUsersScreen>
    with SingleTickerProviderStateMixin {
  final CloudInstantChatService _service = CloudInstantChatService();

  Timer? _searchTimer;
  Timer? _heartbeatTimer;
  StreamSubscription<InstantChatMatch?>? _matchSubscription;

  late final AnimationController _animationController;

  bool _starting = true;
  bool _navigating = false;
  bool _searchInProgress = false;
  bool _searchCancelled = false;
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
    _searchCancelled = false;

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
        mode: widget.mode,
      );

      if (!mounted) return;

      setState(() {
        _starting = false;
        _status = 'Looking for someone live...';
      });

      await _matchSubscription?.cancel();

      _matchSubscription = _service.watchMatch().listen((match) {
        if (match != null && !_navigating && !_searchCancelled && mounted) {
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
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: YezorColors.surface,
        ),
      );
    }
  }

  Future<void> _runMatchSearch() async {
    if (_navigating || _searchInProgress || _searchCancelled || !mounted) {
      return;
    }

    _searchInProgress = true;

    try {
      final match = await _service.findMatch();

      if (!mounted || _searchCancelled || _navigating) {
        return;
      }

      if (match != null) {
        await _openMatchedChat(match);
      }
    } catch (error) {
      if (!mounted || _searchCancelled || _navigating) {
        return;
      }

      setState(() {
        _status = 'Still looking for someone live...';
      });
    } finally {
      _searchInProgress = false;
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
        builder: (_) => widget.mode == 'video'
            ? InstantVideoCallScreen(
                channelName: 'instant_${match.sessionId}',
                name: match.otherUserName,
              )
            : InstantChatRoomScreen(
                chatId: match.sessionId,
                otherUserId: match.otherUserId,
                name: match.otherUserName,
                mode: widget.mode,
              ),
      ),
    );

    if (!mounted) return;

    _navigating = false;

    if (shouldSearchAgain == true) {
      _searchCancelled = false;
      _searchInProgress = false;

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
    if (_searchCancelled) return;

    _searchCancelled = true;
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
        backgroundColor: YezorColors.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Finding your spark',
                            style: TextStyle(
                              color: YezorColors.textPrimary,
                              fontSize: 27,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.mode == 'video'
                                ? 'Video matching'
                                : 'Live matching',
                            style: const TextStyle(
                              color: YezorColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _cancelSearch,
                      style: TextButton.styleFrom(
                        foregroundColor: YezorColors.primary,
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                AnimatedBuilder(
                  animation: _animationController,
                  builder: (context, child) {
                    final progress = _animationController.value;

                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Transform.scale(
                          scale: 0.90 + (progress * 0.22),
                          child: Opacity(
                            opacity: 1 - progress,
                            child: Container(
                              width: 190,
                              height: 190,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: YezorColors.primary,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Transform.scale(
                          scale: 0.82 + (progress * 0.16),
                          child: Opacity(
                            opacity: (1 - progress) * 0.65,
                            child: Container(
                              width: 160,
                              height: 160,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: YezorColors.primary.withValues(
                                  alpha: 0.07,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Container(
                          width: 118,
                          height: 118,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: YezorColors.surface,
                            border: Border.all(
                              color: YezorColors.primary.withValues(
                                alpha: 0.20,
                              ),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: YezorColors.primary.withValues(
                                  alpha: 0.14,
                                ),
                                blurRadius: 32,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.bolt_rounded,
                            color: YezorColors.primary,
                            size: 52,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 48),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    _status,
                    key: ValueKey(_status),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: YezorColors.textPrimary,
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _starting
                      ? 'Getting your live profile ready'
                      : 'We are checking active people who match your vibe',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: YezorColors.textSecondary,
                    height: 1.5,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: YezorColors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: YezorColors.border),
                    boxShadow: [
                      BoxShadow(
                        color: YezorColors.textPrimary.withValues(alpha: 0.035),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            color: YezorColors.primary,
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Your live search',
                            style: TextStyle(
                              color: YezorColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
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
                        value: '${widget.ageMin} – ${widget.ageMax}',
                        showDivider: false,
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
  const _FilterLine({
    required this.label,
    required this.value,
    this.showDivider = true,
  });

  final String label;
  final String value;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 82,
                child: Text(
                  label,
                  style: const TextStyle(
                    color: YezorColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: YezorColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showDivider) const Divider(height: 1, color: YezorColors.border),
      ],
    );
  }
}
