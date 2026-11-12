import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth/login.dart';
import 'shell/admin_shell.dart';
import 'theme.dart';
import 'widgets/shared.dart';

class AppliancesApp extends StatefulWidget {
  const AppliancesApp({super.key, this.authClient});
  final SupabaseClient? authClient;
  @override
  State<AppliancesApp> createState() => _AppliancesAppState();
}

class _AppliancesAppState extends State<AppliancesApp> {
  bool dark = false;
  bool demoAuthenticated = false;
  bool splashComplete = false;
  AppThemePalette palette = AppThemePalette.ocean;
  static const _palettePreferenceKey = 'admin_theme_palette';
  bool get authenticated {
    if (widget.authClient == null) return demoAuthenticated;
    return widget.authClient!.auth.currentSession != null &&
        hasAdminAccess(widget.authClient!.auth.currentUser?.id);
  }

  String get displayName {
    final metadata = widget.authClient?.auth.currentUser?.userMetadata;
    final firstName = metadata?['first_name'] as String?;
    return firstName?.trim().isNotEmpty == true ? firstName! : 'Administrator';
  }

  @override
  void initState() {
    super.initState();
    _completeSplash();
    _loadPalette();
  }

  Future<void> _loadPalette() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final savedPalette = AppThemePalette.fromName(
        preferences.getString(_palettePreferenceKey),
      );
      if (mounted && savedPalette != palette) {
        setState(() => palette = savedPalette);
      }
    } catch (_) {}
  }

  void _updatePalette(AppThemePalette value) {
    if (palette == value) return;
    setState(() => palette = value);
    unawaited(_savePalette(value));
  }

  Future<void> _savePalette(AppThemePalette value) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_palettePreferenceKey, value.name);
    } catch (_) {}
  }

  Future<void> _completeSplash() async {
    await Future<void>.delayed(const Duration(seconds: 5));
    if (mounted) setState(() => splashComplete = true);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'BinSmart Home',
      theme: buildWorkspaceTheme(palette: palette, dark: dark),
      builder: (context, child) => _WaterTapFeedback(
        color: Theme.of(context).colorScheme.secondary,
        child: child ?? const SizedBox.shrink(),
      ),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 650),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: .985, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: !splashComplete
            ? const _StartupSplash(key: ValueKey('startup-splash'))
            : authenticated
            ? AdminShell(
                key: const ValueKey('admin-shell'),
                authClient: widget.authClient,
                displayName: displayName,
                dark: dark,
                onThemeChanged: (value) => setState(() => dark = value),
                palette: palette,
                onPaletteChanged: _updatePalette,
                onLogout: () async {
                  await widget.authClient?.auth.signOut();
                  if (mounted) setState(() => demoAuthenticated = false);
                },
              )
            : LoginScreen(
                key: const ValueKey('login-screen'),
                authClient: widget.authClient,
                onAuthenticated: () => setState(() => demoAuthenticated = true),
              ),
      ),
    );
  }
}

class _WaterTapFeedback extends StatefulWidget {
  const _WaterTapFeedback({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  State<_WaterTapFeedback> createState() => _WaterTapFeedbackState();
}

class _WaterTapFeedbackState extends State<_WaterTapFeedback>
    with TickerProviderStateMixin {
  final List<_TapRipple> _ripples = [];

  void _addRipple(PointerDownEvent event) {
    final ripple = _TapRipple(
      position: event.localPosition,
      controller: AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 680),
      ),
    );
    ripple.controller.addStatusListener((status) {
      if (status != AnimationStatus.completed || !mounted) return;
      setState(() => _ripples.remove(ripple));
      ripple.controller.dispose();
    });
    setState(() => _ripples.add(ripple));
    ripple.controller.forward();
  }

  @override
  void dispose() {
    for (final ripple in _ripples) {
      ripple.controller.dispose();
    }
    _ripples.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _addRipple,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _TapRipplePainter(
                  ripples: List<_TapRipple>.unmodifiable(_ripples),
                  color: widget.color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TapRipple {
  const _TapRipple({required this.position, required this.controller});

  final Offset position;
  final AnimationController controller;
}

class _TapRipplePainter extends CustomPainter {
  _TapRipplePainter({required this.ripples, required this.color})
    : super(
        repaint: Listenable.merge(
          ripples.map((ripple) => ripple.controller).toList(),
        ),
      );

  final List<_TapRipple> ripples;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final ripple in ripples) {
      final progress = ripple.controller.value;
      final radius = 76 * Curves.easeOutCubic.transform(progress);
      final fade = 1 - progress;
      final center = ripple.position;

      if (radius > 0) {
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..shader = RadialGradient(
              colors: [
                color.withValues(alpha: .13 * fade),
                color.withValues(alpha: .055 * fade),
                color.withValues(alpha: 0),
              ],
              stops: const [0, .52, 1],
            ).createShader(Rect.fromCircle(center: center, radius: radius)),
        );
      }

      for (var ring = 0; ring < 3; ring++) {
        final ringProgress = (progress - ring * .14).clamp(0.0, 1.0);
        if (progress < ring * .14) continue;
        canvas.drawCircle(
          center,
          76 * Curves.easeOutCubic.transform(ringProgress),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6 - ring * .25
            ..color = color.withValues(
              alpha: .3 * (1 - ringProgress) * (1 - ring * .18),
            ),
        );
      }

      final bounce = 1 + .24 * (1 - progress) * math.sin(progress * math.pi);
      canvas.drawCircle(
        center,
        8 * bounce * fade,
        Paint()..color = color.withValues(alpha: .2 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TapRipplePainter oldDelegate) =>
      !identical(ripples, oldDelegate.ripples) || color != oldDelegate.color;
}

class _StartupSplash extends StatelessWidget {
  const _StartupSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.primary,
      body: Stack(
        children: [
          Positioned(
            right: -54,
            bottom: -70,
            child: IgnorePointer(
              child: Icon(
                Icons.home_work_rounded,
                size: 310,
                color: colors.onPrimary.withValues(alpha: .045),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const BrandMark(),
                          const SizedBox(height: 10),
                          Text(
                            'ADMIN OPERATIONS',
                            style: TextStyle(
                              color: colors.secondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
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
        ],
      ),
    );
  }
}
