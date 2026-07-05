import 'package:flutter/material.dart';

import '../../../../core/theme/zenya_theme.dart';

import '../../services/instant_chat_service.dart';
import 'instant_chat_users_screen.dart';

class InstantChatScreen extends StatefulWidget {
  const InstantChatScreen({super.key});

  @override
  State<InstantChatScreen> createState() => _InstantChatScreenState();
}

class _InstantChatScreenState extends State<InstantChatScreen> {
  static const Color background = ZenyaColors.background;
  static const Color surface = ZenyaColors.surface;
  static const Color border = ZenyaColors.border;
  static const Color primary = ZenyaColors.primary;
  static const Color muted = ZenyaColors.textMuted;

  final _service = InstantChatService.instance;
  final _cityController = TextEditingController();

  final List<String> _selectedGenders = [];
  final List<String> _selectedDesires = [];
  final List<String> _selectedLookingFor = [];

  String _country = 'Sri Lanka';
  double _ageMin = 18;
  double _ageMax = 60;
  bool _loading = false;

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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(backgroundColor: surface, content: Text(message)));
  }

  Widget _sectionTitle(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: const TextStyle(color: muted, fontSize: 12, height: 1.4),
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
      spacing: 8,
      runSpacing: 9,
      children: options.map((option) {
        final active = selected.contains(option);

        return GestureDetector(
          onTap: () => _toggle(selected, option),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: active ? primary.withValues(alpha: 0.16) : surface,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: active ? primary : border),
            ),
            child: Text(
              option,
              style: TextStyle(
                color: active ? primary : Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Column(
          children: [
            Text(
              'Instant Chat',
              style: TextStyle(
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Find someone online now',
              style: TextStyle(
                color: muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: primary.withValues(alpha: 0.60)),
                ),
                child: const Row(
                  children: [
                    _InstantIcon(),
                    SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Choose who you want to meet. Zenya will show active Instant Chat users matching your filters.',
                        style: TextStyle(
                          color: muted,
                          height: 1.45,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _sectionTitle(
                'Gender',
                subtitle: 'Who would you like to chat with?',
              ),
              _multiSelect(options: _genderOptions, selected: _selectedGenders),
              _sectionTitle(
                'Desires',
                subtitle: 'Optional. Select one or more.',
              ),
              _multiSelect(options: _desireOptions, selected: _selectedDesires),
              _sectionTitle('Looking for'),
              _multiSelect(
                options: _lookingForOptions,
                selected: _selectedLookingFor,
              ),
              _sectionTitle('Location'),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _country,
                    isExpanded: true,
                    dropdownColor: surface,
                    iconEnabledColor: primary,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                    items: _countryOptions.map((country) {
                      return DropdownMenuItem(
                        value: country,
                        child: Text(country),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => _country = value);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _cityController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'City',
                  hintStyle: const TextStyle(color: muted),
                  filled: true,
                  fillColor: surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: primary),
                  ),
                ),
              ),
              _sectionTitle('Age range'),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text(
                          '${_ageMin.round()} years',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${_ageMax.round()} years',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    RangeSlider(
                      values: RangeValues(_ageMin, _ageMax),
                      min: 18,
                      max: 80,
                      divisions: 62,
                      activeColor: primary,
                      inactiveColor: border,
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
              const SizedBox(height: 30),
              SizedBox(
                width: double.infinity,
                height: 58,
                child: FilledButton(
                  onPressed: _loading ? null : _startInstantChat,
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    disabledBackgroundColor: primary.withValues(alpha: 0.35),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: _loading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'Find Instant Chats',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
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

class _InstantIcon extends StatelessWidget {
  const _InstantIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: const BoxDecoration(
        color: ZenyaColors.primary,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 30),
    );
  }
}
