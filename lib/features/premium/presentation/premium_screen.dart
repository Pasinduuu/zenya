import 'package:flutter/material.dart';

import '../../../core/theme/yezor_theme.dart';
import '../../../shared/ui/yezor_components.dart';

class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  int _selectedPlan = 1;

  static const List<_PremiumPlan> _plans = [
    _PremiumPlan(
      title: '1 Month',
      subtitle: 'Billed monthly',
      price: r'$29.99',
      weeklyPrice: r'$7.50 per week',
      badge: '',
    ),
    _PremiumPlan(
      title: '6 Months',
      subtitle: 'Billed every 6 months',
      price: r'$104.99',
      weeklyPrice: r'$4.37 per week',
      badge: 'Most Popular',
    ),
    _PremiumPlan(
      title: '12 Months',
      subtitle: 'Billed annually',
      price: r'$149.99',
      weeklyPrice: r'$2.88 per week',
      badge: 'Best Value',
    ),
  ];

  void _continuePurchase() {
    final plan = _plans[_selectedPlan];

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: YezorColors.background,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    gradient: YezorColors.primaryGradient,
                    shape: BoxShape.circle,
                    boxShadow: YezorShadows.glow,
                  ),
                  child: const Icon(
                    Icons.workspace_premium_rounded,
                    color: Colors.white,
                    size: 37,
                  ),
                ),
                const SizedBox(height: 18),
                Text('${plan.title} selected', style: YezorText.sectionTitle),
                const SizedBox(height: 8),
                Text(
                  '${plan.price} · ${plan.subtitle}',
                  textAlign: TextAlign.center,
                  style: YezorText.muted,
                ),
                const SizedBox(height: 18),
                const Text(
                  'The subscription page is ready. Apple StoreKit and Google Play Billing still need to be connected before real payments can be processed.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: YezorColors.textSecondary,
                    fontSize: 14,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Got it'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showLegal(String title) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: YezorColors.background,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: YezorText.sectionTitle),
                const SizedBox(height: 12),
                const Text(
                  'This content will be connected to the final Yezor legal documents before release.',
                  textAlign: TextAlign.center,
                  style: YezorText.muted,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YezorColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  YezorIconButton(
                    icon: Icons.close_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            'Restore Purchases will be connected with StoreKit and Google Play Billing.',
                          ),
                        ),
                      );
                    },
                    child: const Text('Restore'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  const _PremiumHero(),
                  const SizedBox(height: 24),
                  const _BenefitsCard(),
                  const SizedBox(height: 26),
                  const Text('Choose your plan', style: YezorText.sectionTitle),
                  const SizedBox(height: 14),
                  ...List.generate(_plans.length, (index) {
                    final plan = _plans[index];

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _PlanCard(
                        plan: plan,
                        selected: _selectedPlan == index,
                        onTap: () {
                          setState(() => _selectedPlan = index);
                        },
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  const Text(
                    'Subscriptions automatically renew unless cancelled at least 24 hours before the end of the current period. Manage or cancel your subscription through your App Store or Google Play account.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: YezorColors.textMuted,
                      fontSize: 11,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 58,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: YezorColors.primaryGradient,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: YezorShadows.glow,
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: _continuePurchase,
                          borderRadius: BorderRadius.circular(20),
                          child: Center(
                            child: Text(
                              'Continue with ${_plans[_selectedPlan].title}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => _showLegal('Terms of Service'),
                        child: const Text('Terms'),
                      ),
                      const SizedBox(width: 12),
                      TextButton(
                        onPressed: () => _showLegal('Privacy Policy'),
                        child: const Text('Privacy'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PremiumHero extends StatelessWidget {
  const _PremiumHero();

  @override
  Widget build(BuildContext context) {
    return YezorCard(
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 26),
      child: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              gradient: YezorColors.primaryGradient,
              shape: BoxShape.circle,
              boxShadow: YezorShadows.glow,
            ),
            child: const Icon(
              Icons.workspace_premium_rounded,
              color: Colors.white,
              size: 52,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Yezor Premium',
            textAlign: TextAlign.center,
            style: YezorText.pageTitle,
          ),
          const SizedBox(height: 10),
          const Text(
            'Unlock more connections, more control and the complete Yezor experience.',
            textAlign: TextAlign.center,
            style: YezorText.muted,
          ),
        ],
      ),
    );
  }
}

class _BenefitsCard extends StatelessWidget {
  const _BenefitsCard();

  static const benefits = [
    'See everyone who liked you',
    'Unlimited likes and rewinds',
    'Advanced discovery filters',
    'Priority profile visibility',
    'Unlimited instant chats',
    'Premium profile badge',
  ];

  @override
  Widget build(BuildContext context) {
    return YezorCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: benefits.map((benefit) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: YezorColors.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: YezorColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    benefit,
                    style: const TextStyle(
                      color: YezorColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.selected,
    required this.onTap,
  });

  final _PremiumPlan plan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: selected
              ? YezorColors.primary.withValues(alpha: 0.08)
              : YezorColors.surface,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: selected ? YezorColors.primary : YezorColors.border,
                  width: selected ? 2 : 1,
                ),
                boxShadow: selected ? YezorShadows.glow : YezorShadows.card,
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 25,
                    height: 25,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? YezorColors.primary
                          : Colors.transparent,
                      border: Border.all(
                        color: selected
                            ? YezorColors.primary
                            : YezorColors.border,
                        width: 2,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 17,
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(plan.title, style: YezorText.cardTitle),
                        const SizedBox(height: 4),
                        Text(plan.subtitle, style: YezorText.muted),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        plan.price,
                        style: const TextStyle(
                          color: YezorColors.text,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        plan.weeklyPrice,
                        style: const TextStyle(
                          color: YezorColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (plan.badge.isNotEmpty)
          Positioned(
            top: -10,
            right: 18,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: YezorColors.primaryGradient,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                plan.badge,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PremiumPlan {
  const _PremiumPlan({
    required this.title,
    required this.subtitle,
    required this.price,
    required this.weeklyPrice,
    required this.badge,
  });

  final String title;
  final String subtitle;
  final String price;
  final String weeklyPrice;
  final String badge;
}
