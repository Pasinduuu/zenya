import 'package:flutter/material.dart';

import '../../../core/theme/yezor_theme.dart';

class YezorSplashScreen extends StatefulWidget {
  const YezorSplashScreen({super.key});

  @override
  State<YezorSplashScreen> createState() => _YezorSplashScreenState();
}

class _YezorSplashScreenState extends State<YezorSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _pulseController;
  late final AnimationController _loaderController;

  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Animation<Offset> _slide;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _loaderController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );

    final entranceCurve = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOutCubic,
    );

    _fade = Tween<double>(begin: 0, end: 1).animate(entranceCurve);

    _scale = Tween<double>(begin: 0.78, end: 1).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeOutBack),
    );

    _slide = Tween<Offset>(
      begin: const Offset(0, 0.16),
      end: Offset.zero,
    ).animate(entranceCurve);

    _pulse = Tween<double>(begin: 0.985, end: 1.025).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _entranceController.forward();
    _pulseController.repeat(reverse: true);
    _loaderController.repeat();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _pulseController.dispose();
    _loaderController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YezorColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: _SplashBackground()),
          SafeArea(
            child: Center(
              child: FadeTransition(
                opacity: _fade,
                child: SlideTransition(
                  position: _slide,
                  child: ScaleTransition(
                    scale: _scale,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ScaleTransition(
                          scale: _pulse,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 34,
                              vertical: 20,
                            ),
                            decoration: BoxDecoration(
                              color: YezorColors.surface.withValues(
                                alpha: 0.96,
                              ),
                              borderRadius: BorderRadius.circular(32),
                              border: Border.all(
                                color: YezorColors.primary.withValues(
                                  alpha: 0.18,
                                ),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: YezorColors.primary.withValues(
                                    alpha: 0.16,
                                  ),
                                  blurRadius: 42,
                                  spreadRadius: 5,
                                ),
                              ],
                            ),
                            child: ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback: (bounds) {
                                return YezorColors.primaryGradient.createShader(
                                  bounds,
                                );
                              },
                              child: const Text(
                                'Yezor',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 60,
                                  height: 1,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -3.2,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 25),
                        Container(
                          width: 44,
                          height: 4,
                          decoration: BoxDecoration(
                            gradient: YezorColors.primaryGradient,
                            borderRadius: BorderRadius.circular(100),
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'Find your people.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: YezorColors.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'Connect authentically.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: YezorColors.textMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 46),
                        _ElegantLoader(controller: _loaderController),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Positioned(
            left: 20,
            right: 20,
            bottom: 34,
            child: SafeArea(
              top: false,
              child: Text(
                'MEET AUTHENTICALLY',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: YezorColors.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SplashBackground extends StatelessWidget {
  const _SplashBackground();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: YezorColors.background)),
        Positioned(
          top: -150,
          right: -120,
          child: _GlowCircle(
            size: 350,
            color: YezorColors.primary.withValues(alpha: 0.15),
          ),
        ),
        Positioned(
          bottom: -180,
          left: -135,
          child: _GlowCircle(
            size: 390,
            color: YezorColors.secondary.withValues(alpha: 0.10),
          ),
        ),
        Positioned(
          top: 240,
          left: -75,
          child: _GlowCircle(
            size: 190,
            color: YezorColors.primarySoft.withValues(alpha: 0.09),
          ),
        ),
      ],
    );
  }
}

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    );
  }
}

class _ElegantLoader extends StatelessWidget {
  const _ElegantLoader({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return SizedBox(
          width: 78,
          height: 15,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(3, (index) {
              final phase = (controller.value - index * 0.18) % 1.0;

              final wave = (1 - (phase - 0.5).abs() * 2).clamp(0.0, 1.0);

              return Transform.scale(
                scale: 0.72 + wave * 0.48,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    gradient: YezorColors.primaryGradient,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: YezorColors.primary.withValues(
                          alpha: 0.12 + wave * 0.24,
                        ),
                        blurRadius: 7 + wave * 7,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
