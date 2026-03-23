import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../providers/auth_providers.dart';
import '../../router/app_router.dart';
import 'package:go_router/go_router.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {

  // ── Animation controllers ─────────────────────────────────────────────────

  late final AnimationController _logoController;
  late final AnimationController _textController;
  late final AnimationController _dotsController;

  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;

  // Three dot pulse animations
  late final List<Animation<double>> _dotOpacities;
  late final List<Animation<double>> _dotScales;

  @override
  void initState() {
    super.initState();

    // Logo fades + scales in
    _logoController = AnimationController(
      duration: const Duration(milliseconds: 700),
      vsync: this,
    );

    _logoFade = CurvedAnimation(
      parent: _logoController,
      curve: Curves.easeOut,
    );

    _logoScale = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );

    // Wordmark + tagline slide up after logo
    _textController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _textFade = CurvedAnimation(
      parent: _textController,
      curve: Curves.easeOut,
    );

    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _textController, curve: Curves.easeOutCubic));

    // Dots loop indefinitely
    _dotsController = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    )..repeat();

    // Stagger each dot by 200ms within the 1400ms loop
    _dotOpacities = List.generate(3, (i) {
      final start = i * 0.15;
      final mid   = start + 0.2;
      final end   = start + 0.4;
      return TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 0.25, end: 1.0), weight: 1),
        TweenSequenceItem(tween: Tween(begin: 1.0,  end: 0.25), weight: 1),
      ]).animate(CurvedAnimation(
        parent: _dotsController,
        curve: Interval(start.clamp(0.0, 1.0), end.clamp(0.1, 1.0), curve: Curves.easeInOut),
      ));
    });

    _dotScales = List.generate(3, (i) {
      final start = i * 0.15;
      final end   = start + 0.4;
      return TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.35), weight: 1),
        TweenSequenceItem(tween: Tween(begin: 1.35, end: 1.0), weight: 1),
      ]).animate(CurvedAnimation(
        parent: _dotsController,
        curve: Interval(start.clamp(0.0, 1.0), end.clamp(0.1, 1.0), curve: Curves.easeInOut),
      ));
    });

    _startSequence();
  }

  Future<void> _startSequence() async {
    // Slight delay then logo in
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoController.forward();

    // Text follows 300ms later
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    _textController.forward();

    // Check auth state after animations have had time to play
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    _checkAuthAndNavigate();
  }

  void _checkAuthAndNavigate() {
    final authState = ref.read(authStateProvider);

    switch (authState.status) {
      case AuthStatus.authenticated:
        context.go(AppRoutes.dashboard);
      case AuthStatus.unauthenticated:
      case AuthStatus.guest:
        context.go(AppRoutes.login);
      case AuthStatus.loading:
        // Still checking — listen for the next state change
        ref.listenManual(authStateProvider, (_, next) {
          if (!mounted) return;
          if (next.status == AuthStatus.authenticated) {
            context.go(AppRoutes.dashboard);
          } else if (next.status != AuthStatus.loading) {
            context.go(AppRoutes.login);
          }
        });
    }
  }

  @override
  void dispose() {
    _logoController.dispose();
    _textController.dispose();
    _dotsController.dispose();
    super.dispose();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Background orbs
          _BackgroundOrbs(isDark: isDark),

          // Main layout — content sits at ~63% down
          Column(
            children: [
              // Top spacer — 62% of screen height
              Expanded(flex: 62, child: const SizedBox.shrink()),

              // Logo + wordmark + tagline
              FadeTransition(
                opacity: _logoFade,
                child: ScaleTransition(
                  scale: _logoScale,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Logomark — two offset circles
                      _Logomark(size: 48),
                      const SizedBox(height: 16),

                      // Wordmark
                      FadeTransition(
                        opacity: _textFade,
                        child: SlideTransition(
                          position: _textSlide,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Taskara',
                                style: AppTheme.displayLarge.copyWith(
                                  color: isDark
                                      ? AppColors.textPrimaryDark
                                      : AppColors.textPrimaryLight,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'YOUR DIGITAL SANCTUARY',
                                style: AppTheme.labelSmall.copyWith(
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                  letterSpacing: 0.22 * 11,
                                  fontSize: 9,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom spacer — remaining space above dots
              Expanded(flex: 28, child: const SizedBox.shrink()),

              // Pulse dots loader
              _PulseDots(
                opacities: _dotOpacities,
                scales: _dotScales,
              ),

              const SizedBox(height: 56),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Logomark ──────────────────────────────────────────────────────────────────

class _Logomark extends StatelessWidget {
  final double size;
  const _Logomark({required this.size});

  @override
  Widget build(BuildContext context) {
    final dotSize = size * 0.52;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          // Back dot — top-left, lower opacity
          Positioned(
            left: 0,
            top: 0,
            child: Container(
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: AppColors.accent.withOpacity(0.45),
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Front dot — bottom-right, full opacity
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: dotSize,
              height: dotSize,
              decoration: const BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pulse dots ────────────────────────────────────────────────────────────────

class _PulseDots extends StatelessWidget {
  final List<Animation<double>> opacities;
  final List<Animation<double>> scales;

  const _PulseDots({required this.opacities, required this.scales});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: AnimatedBuilder(
            animation: Listenable.merge([opacities[i], scales[i]]),
            builder: (context, _) {
              return Opacity(
                opacity: opacities[i].value,
                child: Transform.scale(
                  scale: scales[i].value,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      }),
    );
  }
}

// ── Background orbs ───────────────────────────────────────────────────────────

class _BackgroundOrbs extends StatelessWidget {
  final bool isDark;
  const _BackgroundOrbs({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        children: [
          // Top-right orb — purple
          Positioned(
            top: -80,
            right: -80,
            child: _Orb(
              size: 280,
              color: AppColors.accent.withOpacity(isDark ? 0.2 : 0.1),
            ),
          ),
          // Bottom-left orb — blue
          Positioned(
            bottom: 80,
            left: -60,
            child: _Orb(
              size: 220,
              color: AppColors.statusOngoing.withOpacity(isDark ? 0.12 : 0.07),
            ),
          ),
        ],
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  final double size;
  final Color color;
  const _Orb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
      ),
    );
  }
}