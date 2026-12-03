import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth_providers.dart';
import '../../router/app_router.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/logo/taskara_logo.dart';
import '../../widgets/taskara/taskara_background.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {

  late final AnimationController _logoController;
  late final AnimationController _textController;

  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _textFade;
  late final Animation<Offset>  _textSlide;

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    // The wordmark is part of the brand artwork, so the device's font size
    // setting leaves it alone.
    return MediaQuery.withNoTextScaling(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: TaskaraBackground(
          child: Stack(
            children: [
              // The indigo glow behind the centre.
              Positioned.fill(
                child: CustomPaint(
                  painter: _GlowPainter(tokens.auth.splashGlow),
                ),
              ),

              // Tile, then the wordmark below it.
              Padding(
                padding: const EdgeInsets.only(
                  bottom: TaskaraMetrics.splashBottomSpace,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FadeTransition(
                        opacity: _logoFade,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: const TaskaraLogoTile(),
                        ),
                      ),
                      const SizedBox(height: TaskaraMetrics.splashWordmarkGap),
                      FadeTransition(
                        opacity: _textFade,
                        child: SlideTransition(
                          position: _textSlide,
                          child: Text(
                            'Taskara',
                            textAlign: TextAlign.center,
                            style: TaskaraText.splashWordmark.copyWith(
                              color: tokens.ink,
                            ),
                          ),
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
    );
  }
}

/// The soft indigo disc behind the splash's tile: [color] at its centre,
/// fading to nothing before its edge, as CSS `radial-gradient(circle, color,
/// transparent 65%)` does.
class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(
      size.width / 2,
      size.height / 2 - TaskaraMetrics.splashGlowRise,
    );
    const half = TaskaraMetrics.splashGlowSize / 2;
    // CSS measures the gradient against the glow's own farthest corner.
    const radius = TaskaraMetrics.splashGlowStop * half * math.sqrt2;

    canvas.drawCircle(
      centre,
      half,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: centre, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) => oldDelegate.color != color;
}
