import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'bouncy_card.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.alignment = Alignment.center,
    this.horizontal = false,
    this.horizontalSize = 84,
    this.showWorkspaceLabel = false,
    this.showBrandName = true,
  });

  final Alignment alignment;
  final bool horizontal;
  final double horizontalSize;
  final bool showWorkspaceLabel;
  final bool showBrandName;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final colors = Theme.of(context).colorScheme;
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 144.0;
        final size = availableWidth
            .clamp(0.0, horizontal ? horizontalSize : 144.0)
            .toDouble();
        final radius = BorderRadius.circular(size * .16);
        final emblem = Image.asset(
          'assets/images/bin_smart_home_logo.png',
          semanticLabel: 'BinSmart Home emblem',
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        );
        final card = Container(
          key: const ValueKey('brand-mark-card'),
          width: size,
          height: size,
          padding: EdgeInsets.all(size * .09),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(colors.primary, Colors.white, .28)!,
                Color.lerp(colors.primary, Colors.white, .12)!,
                Color.lerp(colors.primary, Colors.black, .12)!,
              ],
              stops: const [0, .48, 1],
            ),
            border: Border.all(
              color: const Color(0xFFDCE3EA).withValues(alpha: .88),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.primary.withValues(alpha: .28),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: .18),
                blurRadius: 7,
                offset: const Offset(-2, -2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(size * .12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: .18),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [Color(0x3DFFFFFF), Color(0x00FFFFFF)],
                    ),
                  ),
                ),
                emblem,
              ],
            ),
          ),
        );

        if (horizontal) {
          return Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    key: const ValueKey('brand-glass-panel'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: .19),
                          colors.primary.withValues(alpha: .20),
                          Colors.white.withValues(alpha: .09),
                        ],
                        stops: const [0, .56, 1],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .38),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: colors.primary.withValues(alpha: .16),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                        BoxShadow(
                          color: Colors.white.withValues(alpha: .08),
                          blurRadius: 12,
                          offset: const Offset(-3, -3),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          top: -75,
                          right: -24,
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(
                              sigmaX: 24,
                              sigmaY: 24,
                            ),
                            child: Container(
                              width: 150,
                              height: 115,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(
                                  0xFF9DE7FF,
                                ).withValues(alpha: .2),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.max,
                          children: [
                            SizedBox(
                              key: const ValueKey('brand-mark-emblem'),
                              width: size,
                              height: size,
                              child: emblem,
                            ),
                            SizedBox(width: size * .18),
                            if (showBrandName || showWorkspaceLabel)
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (showBrandName)
                                      Text(
                                        'BinSmart Home',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: colors.onPrimary,
                                          fontSize: (size * .23).clamp(
                                            12.0,
                                            18.0,
                                          ),
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -.35,
                                        ),
                                      ),
                                    if (showWorkspaceLabel) ...[
                                      if (showBrandName)
                                        const SizedBox(height: 4),
                                      Text(
                                        'SMART LIVING · ADMIN WORKSPACE',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: colors.onPrimary.withValues(
                                            alpha: .84,
                                          ),
                                          fontSize: (size * .22).clamp(
                                            7.5,
                                            9.0,
                                          ),
                                          height: 1.15,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: .25,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Align(
          alignment: alignment,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: alignment.x < 0
                ? CrossAxisAlignment.start
                : alignment.x > 0
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.center,
            children: [
              card,
              if (showBrandName) ...[
                SizedBox(height: size * .09),
                Text(
                  'BinSmart Home',
                  textAlign: alignment.x < 0
                      ? TextAlign.left
                      : alignment.x > 0
                      ? TextAlign.right
                      : TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onPrimary,
                    fontSize: (size * .125).clamp(12.0, 18.0),
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.35,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final pagePadding = MediaQuery.sizeOf(context).width < 600 ? 16.0 : 32.0;
    return SingleChildScrollView(
      padding: EdgeInsets.all(pagePadding),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 30),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class MetallicPanel extends StatelessWidget {
  const MetallicPanel({
    super.key,
    required this.child,
    this.watermark = Icons.home_work_rounded,
    this.padding = EdgeInsets.zero,
    this.borderRadius = 18,
    this.margin = EdgeInsets.zero,
    this.watermarkSize = 116,
  });

  final Widget child;
  final IconData watermark;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final EdgeInsetsGeometry margin;
  final double watermarkSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: dark ? .12 : .07),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: colors.primary.withValues(alpha: dark ? .23 : .14),
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(colors.surface, colors.primary, dark ? .13 : .055)!,
                colors.surface,
                Color.lerp(
                  colors.surface,
                  colors.secondary,
                  dark ? .07 : .035,
                )!,
              ],
              stops: const [0, .52, 1],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 48,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          colors.onSurface.withValues(alpha: dark ? .045 : .22),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -watermarkSize * .18,
                bottom: -watermarkSize * .22,
                child: IgnorePointer(
                  child: Icon(
                    watermark,
                    size: watermarkSize,
                    color: colors.primary.withValues(alpha: dark ? .07 : .045),
                  ),
                ),
              ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class MetricCard extends StatelessWidget {
  const MetricCard(
    this.label,
    this.value,
    this.delta,
    this.icon,
    this.color, {
    super.key,
  });
  final String label;
  final String value;
  final String delta;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      child: BouncyCard(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Icon(icon, color: color, size: 19),
                ],
              ),
              const SizedBox(height: 13),
              Text(
                value,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                delta,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
