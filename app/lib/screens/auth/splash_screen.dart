import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../providers/auth_providers.dart';
import '../../router/app_router.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {

  late final AnimationController _logoController;
  late final AnimationController _textController;
  late final AnimationController _dotsController;

  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _textFade;
  late final Animation<Offset>  _textSlide;

  late final List<Animation<double>> _dotOpacities;
  late final List<Animation<double>> _dotScales;

  @override
  void initState() {
    super.initState();

    _logoController = AnimationController(
      duration: const Duration(milliseconds: 700),
      vsync: this,
    );
    _logoFade = CurvedAnimation(parent: _logoController, curve: Curves.easeOut);
    _logoScale = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );

    _textController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _textFade = CurvedAnimation(parent: _textController, curve: Curves.easeOut);
    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _textController, curve: Curves.easeOutCubic));

    _dotsController = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    )..repeat();

    _dotOpacities = List.generate(3, (i) {
      final start = i * 0.15;
      final end   = (start + 0.4).clamp(0.1, 1.0);
      return TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 0.25, end: 1.0), weight: 1),
        TweenSequenceItem(tween: Tween(begin: 1.0,  end: 0.25), weight: 1),
      ]).animate(CurvedAnimation(
        parent: _dotsController,
        curve: Interval(start.clamp(0.0, 0.9), end, curve: Curves.easeInOut),
      ));
    });

    _dotScales = List.generate(3, (i) {
      final start = i * 0.15;
      final end   = (start + 0.4).clamp(0.1, 1.0);
      return TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.35), weight: 1),
        TweenSequenceItem(tween: Tween(begin: 1.35, end: 1.0), weight: 1),
      ]).animate(CurvedAnimation(
        parent: _dotsController,
        curve: Interval(start.clamp(0.0, 0.9), end, curve: Curves.easeInOut),
      ));
    });

    _startSequence();
  }

  Future<void> _startSequence() async {
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoController.forward();

    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    _textController.forward();

    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    _checkAuthAndNavigate();
  }

  void _checkAuthAndNavigate() {
    final authState = ref.read(authStateProvider);
    switch (authState.status) {
      case AuthStatus.authenticated:
      case AuthStatus.guest:
        context.go(AppRoutes.dashboard);
      case AuthStatus.unauthenticated:
        context.go(AppRoutes.login);
      case AuthStatus.loading:
        ref.listenManual<AuthState>(authStateProvider, (_, next) {
          if (!mounted) return;
          if (next.status == AuthStatus.authenticated ||
              next.status == AuthStatus.guest) {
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size   = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SizedBox.expand(
        child: Stack(
          children: [

            // ── Blurred orbs ────────────────────────────────────────────────
            // Top-right purple orb
            Positioned(
              top: -size.height * 0.12,
              right: -size.width * 0.2,
              child: _BlurOrb(
                size: size.width * 0.75,
                color: AppColors.accent.withOpacity(isDark ? 0.22 : 0.13),
              ),
            ),
            // Bottom-left blue orb
            Positioned(
              bottom: size.height * 0.08,
              left: -size.width * 0.18,
              child: _BlurOrb(
                size: size.width * 0.65,
                color: AppColors.statusOngoing.withOpacity(isDark ? 0.14 : 0.08),
              ),
            ),

            // ── Centred content ──────────────────────────────────────────────
            Positioned.fill(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [

                  // Push content to ~58% down the screen
                  const Spacer(flex: 10),

                  // Logomark
                  FadeTransition(
                    opacity: _logoFade,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: const _Logomark(size: 52),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Wordmark + tagline
                  FadeTransition(
                    opacity: _textFade,
                    child: SlideTransition(
                      position: _textSlide,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Taskara',
                            textAlign: TextAlign.center,
                            style: AppTheme.displayLarge.copyWith(
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'YOUR DIGITAL SANCTUARY',
                            textAlign: TextAlign.center,
                            style: AppTheme.labelSmall.copyWith(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                              fontSize: 10,
                              letterSpacing: 3.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const Spacer(flex: 4),

                  // Pulse dots
                  _PulseDots(
                    opacities: _dotOpacities,
                    scales: _dotScales,
                  ),

                  const SizedBox(height: 52),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Blurred orb ───────────────────────────────────────────────────────────────

class _BlurOrb extends StatelessWidget {
  final double size;
  final Color color;

  const _BlurOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
        ),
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
    final dot = size * 0.50;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned(
            left: 0, top: 0,
            child: Container(
              width: dot, height: dot,
              decoration: BoxDecoration(
                color: AppColors.accent.withOpacity(0.45),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            right: 0, bottom: 0,
            child: Container(
              width: dot, height: dot,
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
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(3, (i) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: AnimatedBuilder(
            animation: Listenable.merge([opacities[i], scales[i]]),
            builder: (_, __) => Opacity(
              opacity: opacities[i].value,
              child: Transform.scale(
                scale: scales[i].value,
                child: Container(
                  width: 7, height: 7,
                  decoration: const BoxDecoration(
                    color: AppColors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}