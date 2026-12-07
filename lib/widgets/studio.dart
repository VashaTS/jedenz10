// ===============================
//  file: lib/widgets/studio.dart
// ===============================
//
// Reusable building blocks of the "TV studio" look: backdrop, scaffold,
// cards, buttons, lives pips, avatar and the countdown ring.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Page width cap so that content stays readable on tablets / landscape.
const double kContentMaxWidth = 720;

/// Gradient studio backdrop with two soft stage-light glows.
class StudioBackdrop extends StatelessWidget {
  final Widget child;
  const StudioBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: s.backdrop,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -1.05),
                    radius: 0.95,
                    colors: [
                      (s.dark ? Palette.electric : const Color(0xFF7FA0FF)).withValues(alpha: s.dark ? 0.22 : 0.28),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-1.0, 1.0),
                    radius: 0.9,
                    colors: [
                      (s.dark ? Palette.violet : const Color(0xFFB7A6FF)).withValues(alpha: s.dark ? 0.20 : 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Scaffold with the studio backdrop. Content is centred and width-capped.
class StudioScaffold extends StatelessWidget {
  final Widget? titleWidget;
  final String? title;
  final Widget? leading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Widget body;
  final Widget? floatingActionButton;
  final EdgeInsetsGeometry padding;
  final double maxWidth;

  const StudioScaffold({
    super.key,
    this.title,
    this.titleWidget,
    this.leading,
    this.actions,
    this.bottom,
    required this.body,
    this.floatingActionButton,
    this.padding = const EdgeInsets.fromLTRB(Gap.l, Gap.s, Gap.l, Gap.l),
    this.maxWidth = kContentMaxWidth,
  });

  @override
  Widget build(BuildContext context) {
    return StudioBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          leading: leading,
          title: titleWidget ?? (title == null ? null : Text(title!)),
          actions: actions,
          bottom: bottom,
        ),
        floatingActionButton: floatingActionButton,
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Padding(padding: padding, child: body),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded surface card.
class StudioCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final double radius;
  final List<BoxShadow>? shadows;

  const StudioCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.l),
    this.color,
    this.borderColor,
    this.onTap,
    this.radius = Radii.l,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: shadows ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: s.dark ? 0.28 : 0.08),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
      ),
      child: Material(
        color: color ?? s.card,
        shape: RoundedRectangleBorder(
          borderRadius: r,
          side: BorderSide(color: borderColor ?? s.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

/// Small section caption above a group of cards.
class SectionTitle extends StatelessWidget {
  final String text;
  final IconData? icon;
  const SectionTitle(this.text, {super.key, this.icon});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.l, Gap.xs, Gap.s),
      child: Row(children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: t.colorScheme.primary),
          const SizedBox(width: Gap.s),
        ],
        Text(
          text.toUpperCase(),
          style: t.textTheme.labelSmall?.copyWith(letterSpacing: 1.4, fontWeight: FontWeight.w800),
        ),
      ]),
    );
  }
}

/// Primary call-to-action: gold (dark theme) / blue (light theme) gradient.
class CtaButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;

  const CtaButton({super.key, required this.label, this.icon, this.onPressed, this.expand = false});

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final enabled = onPressed != null;
    final fg = enabled ? s.ctaText : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38);
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.m),
          gradient: enabled
              ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: s.cta)
              : null,
          color: enabled ? null : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
          boxShadow: enabled
              ? [BoxShadow(color: s.cta.last.withValues(alpha: s.dark ? 0.38 : 0.30), blurRadius: 18, offset: const Offset(0, 6))]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.m),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.xl - 2, vertical: Gap.m),
                child: Row(
                  mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 22, color: fg), const SizedBox(width: Gap.s)],
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg, fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Verdict buttons (Dobra / Zła): solid green / red with readable text.
class VerdictButton extends StatelessWidget {
  final bool good;
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  const VerdictButton({
    super.key,
    required this.good,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final bg = good ? s.good : s.bad;
    final fg = s.dark ? const Color(0xFF07140F) : Colors.white;
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 24),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: const Size(0, 56),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 17),
      ),
    );
  }
}

/// A rounded, tinted label.
class Pill extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? color;
  const Pill(this.text, {super.key, this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: 6),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 15, color: c), const SizedBox(width: 6)],
        Flexible(
          child: Text(text,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

/// Lives as glowing gold lights.
class LivesPips extends StatelessWidget {
  final int lives;
  final double size;
  final Color? color;
  const LivesPips({super.key, required this.lives, this.size = 14, this.color});

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final c = color ?? s.gold;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: size * 0.4,
      runSpacing: size * 0.4,
      children: List.generate(
        lives,
        (_) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.3, -0.3),
              colors: [Color.lerp(c, Colors.white, 0.55)!, c],
            ),
            boxShadow: s.dark ? [BoxShadow(color: c.withValues(alpha: 0.65), blurRadius: size * 0.7)] : null,
          ),
        ),
      ),
    );
  }
}

/// Round avatar with a coloured ring. The default silhouette is dark on
/// transparent, so it sits on a light disc.
class PlayerAvatar extends StatelessWidget {
  final ImageProvider image;
  final double radius;
  final Color? ring;
  final bool dimmed;
  const PlayerAvatar({super.key, required this.image, this.radius = 24, this.ring, this.dimmed = false});

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final r = ring ?? s.gold;
    return Opacity(
      opacity: dimmed ? 0.5 : 1,
      child: Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [r, Color.lerp(r, Colors.white, 0.35)!],
          ),
        ),
        child: CircleAvatar(
          radius: radius,
          backgroundColor: const Color(0xFFDCE4FF),
          backgroundImage: image,
        ),
      ),
    );
  }
}

/// Circular countdown: arc shrinks with time, goes red in the last seconds.
class CountdownRing extends StatelessWidget {
  final int remaining;
  final int total;
  final double size;
  final String? caption;
  const CountdownRing({super.key, required this.remaining, required this.total, this.size = 84, this.caption});

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final low = remaining <= 3;
    final color = low ? s.bad : Theme.of(context).colorScheme.primary;
    final value = total <= 0 ? 0.0 : (remaining / total).clamp(0.0, 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: const Duration(milliseconds: 900),
        curve: Curves.linear,
        builder: (context, v, _) => CustomPaint(
          painter: _RingPainter(
            value: v,
            color: color,
            track: s.dark ? Colors.white.withValues(alpha: 0.10) : s.border,
            glow: s.dark,
          ),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 250),
                style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                      color: low ? s.bad : Theme.of(context).colorScheme.onSurface,
                      fontSize: size * 0.34,
                      fontWeight: FontWeight.w800,
                    ),
                child: Text('$remaining'),
              ),
              if (caption != null)
                Text(caption!, style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: size * 0.13)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;
  final Color track;
  final bool glow;
  _RingPainter({required this.value, required this.color, required this.track, required this.glow});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.095;
    final rect = Offset(stroke / 2, stroke / 2) & Size(size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke
      ..color = color;
    if (glow) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = stroke
          ..color = color.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}
