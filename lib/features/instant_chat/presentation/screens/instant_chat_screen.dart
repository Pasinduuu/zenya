import 'package:flutter/material.dart';

import '../../../../core/theme/yezor_theme.dart';

import '../../services/instant_chat_service.dart';
import 'instant_chat_users_screen.dart';

class InstantChatScreen extends StatefulWidget {
  const InstantChatScreen({super.key});

  @override
  State<InstantChatScreen> createState() => _InstantChatScreenState();
}

class _InstantChatScreenState extends State<InstantChatScreen> {
  final _service = InstantChatService.instance;
  final _cityController = TextEditingController();

  final List<String> _selectedGenders = [];
  final List<String> _selectedDesires = [];
  final List<String> _selectedLookingFor = [];

  String _country = 'Sri Lanka';
  double _ageMin = 18;
  double _ageMax = 60;
  bool _loading = false;
  String _chatMode = 'text';

  final _genderOptions = const [
    'Male',
    'Female',
    'Trans Male',
    'Trans Female',
    'Non-Binary',
    'Couple',
    'Other',
  ];

  final _desireOptions = const [
    'Dominant',
    'Submissive',
    'Switch',
    'Brat',
    'Rigger',
    'Rope Bunny',
    'Exhibitionist',
    'Voyeur',
    'Roleplay',
    'All-Rounder',
  ];

  final _lookingForOptions = const [
    'Friends',
    'Dating',
    'Kinky Dates',
    'Long-term Relationship',
    'Casual',
    'NSA',
    'BDSM Lovers',
  ];

  final _countryOptions = const [
    'Sri Lanka',
    'Australia',
    'United States',
    'United Kingdom',
    'Canada',
    'India',
    'Other',
  ];

  @override
  void dispose() {
    _cityController.dispose();
    super.dispose();
  }

  void _toggle(List<String> selected, String value) {
    setState(() {
      selected.contains(value) ? selected.remove(value) : selected.add(value);
    });
  }

  Future<void> _startInstantChat() async {
    if (_selectedGenders.isEmpty) {
      _showMessage('Select at least one gender.');
      return;
    }

    if (_selectedLookingFor.isEmpty) {
      _showMessage('Select what you are looking for.');
      return;
    }

    setState(() => _loading = true);

    try {
      await _service.activateInstantChat(
        genders: _selectedGenders,
        desires: _selectedDesires,
        lookingFor: _selectedLookingFor,
        country: _country,
        city: _cityController.text.trim(),
        ageMin: _ageMin.round(),
        ageMax: _ageMax.round(),
        mode: _chatMode,
      );

      if (!mounted) return;

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InstantChatUsersScreen(
            selectedGenders: _selectedGenders,
            selectedDesires: _selectedDesires,
            selectedLookingFor: _selectedLookingFor,
            country: _country,
            city: _cityController.text.trim(),
            ageMin: _ageMin.round(),
            ageMax: _ageMax.round(),
            mode: _chatMode,
          ),
        ),
      );
    } catch (error) {
      _showMessage('Instant Chat failed. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: YezorColors.surface, content: Text(message)),
    );
  }

  Widget _sectionTitle(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: YezorText.sectionTitle),
          if (subtitle != null) ...[
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: const TextStyle(
                color: YezorColors.textSecondary,
                fontSize: 13,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _multiSelect({
    required List<String> options,
    required List<String> selected,
  }) {
    return Wrap(
      spacing: 9,
      runSpacing: 10,
      children: options.map((option) {
        final active = selected.contains(option);

        return InkWell(
          onTap: () => _toggle(selected, option),
          borderRadius: BorderRadius.circular(YezorRadius.pill),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: active
                  ? YezorColors.primary.withValues(alpha: 0.10)
                  : YezorColors.surface,
              borderRadius: BorderRadius.circular(YezorRadius.pill),
              border: Border.all(
                color: active ? YezorColors.primary : YezorColors.border,
                width: active ? 1.4 : 1,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: YezorColors.primary.withValues(alpha: 0.08),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 180),
              style: TextStyle(
                color: active ? YezorColors.primary : YezorColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
              child: Text(option),
            ),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YezorColors.background,
      appBar: AppBar(
        backgroundColor: YezorColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: YezorColors.textPrimary),
        titleSpacing: 4,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Instant Chat',
              style: TextStyle(
                color: YezorColors.textPrimary,
                fontSize: 25,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.7,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Meet someone online right now',
              style: TextStyle(
                color: YezorColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 42),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      YezorColors.primary.withValues(alpha: 0.11),
                      YezorColors.surface,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: YezorColors.primary.withValues(alpha: 0.18),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: YezorColors.primary.withValues(alpha: 0.06),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: const Row(
                  children: [
                    _InstantIcon(),
                    SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Go live. Meet instantly.',
                            style: TextStyle(
                              color: YezorColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.3,
                            ),
                          ),
                          SizedBox(height: 5),
                          Text(
                            'Set your vibe and Yezor will connect you with someone active now.',
                            style: TextStyle(
                              color: YezorColors.textSecondary,
                              height: 1.45,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _sectionTitle(
                'Choose chat type',
                subtitle:
                    'Start with normal text chat or match for a video chat.',
              ),
              Row(
                children: [
                  Expanded(
                    child: _ModeCard(
                      active: _chatMode == 'text',
                      icon: Icons.chat_bubble_rounded,
                      title: 'Text Chat',
                      subtitle: 'Fast normal chat',
                      onTap: () => setState(() => _chatMode = 'text'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ModeCard(
                      active: _chatMode == 'video',
                      icon: Icons.videocam_rounded,
                      title: 'Video Chat',
                      subtitle: 'Live video match',
                      onTap: () => setState(() => _chatMode = 'video'),
                    ),
                  ),
                ],
              ),
              _sectionTitle(
                'Who are you into?',
                subtitle: 'Choose one or more genders.',
              ),
              _multiSelect(options: _genderOptions, selected: _selectedGenders),
              _sectionTitle(
                'Your vibe',
                subtitle: 'Optional. Pick the desires that fit the moment.',
              ),
              _multiSelect(options: _desireOptions, selected: _selectedDesires),
              _sectionTitle('What are you looking for?'),
              _multiSelect(
                options: _lookingForOptions,
                selected: _selectedLookingFor,
              ),
              _sectionTitle(
                'Location',
                subtitle: 'Narrow down who appears in your live search.',
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: YezorColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: YezorColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _country,
                    isExpanded: true,
                    dropdownColor: YezorColors.surface,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: YezorColors.primary,
                    ),
                    style: const TextStyle(
                      color: YezorColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                    items: _countryOptions.map((country) {
                      return DropdownMenuItem(
                        value: country,
                        child: Text(country),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _country = value);
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(height: 11),
              TextField(
                controller: _cityController,
                style: const TextStyle(
                  color: YezorColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'City',
                  hintStyle: const TextStyle(color: YezorColors.textMuted),
                  prefixIcon: const Icon(
                    Icons.location_on_outlined,
                    color: YezorColors.textMuted,
                  ),
                  filled: true,
                  fillColor: YezorColors.surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 17,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: YezorColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(
                      color: YezorColors.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              _sectionTitle(
                'Age range',
                subtitle: 'Choose the age range you want to meet.',
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(17, 17, 17, 10),
                decoration: BoxDecoration(
                  color: YezorColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: YezorColors.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _AgeBadge(value: _ageMin.round()),
                        const Spacer(),
                        const Text(
                          'to',
                          style: TextStyle(
                            color: YezorColors.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        _AgeBadge(value: _ageMax.round()),
                      ],
                    ),
                    const SizedBox(height: 7),
                    RangeSlider(
                      values: RangeValues(_ageMin, _ageMax),
                      min: 18,
                      max: 80,
                      divisions: 62,
                      activeColor: YezorColors.primary,
                      inactiveColor: YezorColors.border,
                      labels: RangeLabels(
                        _ageMin.round().toString(),
                        _ageMax.round().toString(),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _ageMin = value.start;
                          _ageMax = value.end;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                height: 60,
                child: FilledButton(
                  onPressed: _loading ? null : _startInstantChat,
                  style: FilledButton.styleFrom(
                    backgroundColor: YezorColors.primary,
                    disabledBackgroundColor: YezorColors.primary.withValues(
                      alpha: 0.35,
                    ),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _loading
                        ? const SizedBox(
                            key: ValueKey('loading'),
                            width: 23,
                            height: 23,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Row(
                            key: ValueKey('button'),
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.bolt_rounded, color: Colors.white),
                              SizedBox(width: 8),
                              Text(
                                'Find someone now',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.active,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool active;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active
          ? YezorColors.primary.withValues(alpha: 0.10)
          : YezorColors.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: active ? YezorColors.primary : YezorColors.border,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: active ? YezorColors.primary : YezorColors.textMuted,
                size: 30,
              ),
              const SizedBox(height: 9),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: active ? YezorColors.primary : YezorColors.textPrimary,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: YezorColors.textMuted,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstantIcon extends StatelessWidget {
  const _InstantIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: const BoxDecoration(
        color: YezorColors.primary,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 30),
    );
  }
}

class _AgeBadge extends StatelessWidget {
  const _AgeBadge({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
      decoration: BoxDecoration(
        color: YezorColors.primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(YezorRadius.pill),
      ),
      child: Text(
        '$value years',
        style: const TextStyle(
          color: YezorColors.primary,
          fontSize: 13,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
