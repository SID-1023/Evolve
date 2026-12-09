import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'theme.dart';

class AT {
  AT._();

  static const Color goldDeep = Color(0xFF3D2A10);
  static const Color goldDark = Color(0xFF5E431B);
  static const Color gold = Color(0xFFE4BE6B);
  static const Color goldLight = Color(0xFFF5D88D);
  static const Color goldLightConst = Color(0xFFF5D88D);

  static const LinearGradient foil = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFF5D88D),
      Color(0xFFE4BE6B),
      Color(0xFFB58534),
    ],
  );

  static Color goldA(double alpha) =>
      gold.withValues(alpha: alpha.clamp(0.0, 1.0));

  static String numeral(int value) => value.toString();

  static String two(int value) => value.toString().padLeft(2, '0');
}

TextStyle atCaps(
  double size, {
  Color? color,
  double spacing = 0,
  FontWeight weight = FontWeight.w700,
  double height = 1.2,
  FontStyle? style,
}) {
  return GoogleFonts.inter(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: spacing,
    color: color ?? AT.gold,
    height: height,
    fontStyle: style,
  );
}

TextStyle atSerif(
  double size, {
  Color? color,
  double letterSpacing = 0,
  double height = 1.2,
  FontWeight weight = FontWeight.w600,
  FontStyle? style,
}) {
  return GoogleFonts.cormorantGaramond(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    color: color ?? AT.goldLight,
    height: height,
    fontStyle: style,
  );
}

TextStyle atOutline(
  double size, {
  double alpha = 1,
  Color? color,
  FontWeight weight = FontWeight.w700,
  double letterSpacing = 0,
}) {
  final resolvedColor = color ?? AT.goldA(alpha);
  return TextStyle(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    color: resolvedColor,
    shadows: [
      Shadow(
        color: resolvedColor.withValues(alpha: 0.38),
        blurRadius: 6,
        offset: const Offset(0, 1),
      ),
    ],
  );
}

class GoldText extends StatelessWidget {
  const GoldText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    return Text(
      data,
      style: (style ?? const TextStyle()).copyWith(
        color: style?.color ?? AT.gold,
      ),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.eyebrow,
    this.color = AT.gold,
  });

  final String title;
  final String? eyebrow;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null && eyebrow!.isNotEmpty)
            Text(
              eyebrow!,
              style:
                  atCaps(10, color: color.withValues(alpha: 0.9), spacing: 2.2),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: atSerif(28, color: color, letterSpacing: 0.1),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class PlateCard extends StatelessWidget {
  const PlateCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.width,
    this.height,
    this.gradient,
    this.borderRadius = 20,
    this.radius,
    this.borderColor,
    this.backgroundColor,
    this.onTap,
    this.guilloche = false,
    this.brackets = false,
    this.highlight = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final Gradient? gradient;
  final double borderRadius;
  final double? radius;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final bool guilloche;
  final bool brackets;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = radius ?? borderRadius;
    final decoration = BoxDecoration(
      borderRadius: BorderRadius.circular(effectiveRadius),
      border: Border.all(
        color: borderColor ?? AT.goldA(0.18),
        width: 1,
      ),
      gradient: gradient ??
          LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: highlight
                ? [C.surface, C.surface.withValues(alpha: 0.92), C.graphite]
                : [
                    C.surface,
                    C.surface.withValues(alpha: 0.96),
                  ],
          ),
      color: backgroundColor,
    );

    final body = Container(
      width: width,
      height: height,
      margin: margin ?? const EdgeInsets.all(0),
      padding: padding,
      decoration: decoration,
      child: guilloche
          ? Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: GuillochePainter(
                        color: AT.gold,
                        opacity: 0.12,
                        layers: 12,
                        lobes: 8,
                        cx: 0.8,
                        cy: 0.15,
                      ),
                    ),
                  ),
                ),
                child,
              ],
            )
          : child,
    );

    if (onTap == null) return body;
    return InkWell(
      borderRadius: BorderRadius.circular(effectiveRadius),
      onTap: onTap,
      child: body,
    );
  }
}

class Reveal extends StatelessWidget {
  const Reveal({
    super.key,
    required this.child,
    this.animate = true,
    this.delay = Duration.zero,
    this.offset = const Offset(0, 16),
    this.duration = const Duration(milliseconds: 420),
    this.visible = true,
  });

  final Widget child;
  final bool animate;
  final Duration delay;
  final Offset offset;
  final Duration duration;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return AnimatedOpacity(
      opacity: animate ? 1 : 1,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: Transform.translate(
        offset: animate ? offset : Offset.zero,
        child: child,
      ),
    );
  }
}

class Collapse extends StatelessWidget {
  const Collapse({
    super.key,
    required this.child,
    this.visible = true,
  });

  final Widget child;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: visible ? child : const SizedBox.shrink(),
    );
  }
}

class Pressable extends StatelessWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 16,
    this.bg,
    this.borderColor,
    this.scale = 1.0,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final Color? bg;
  final Color? borderColor;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: scale,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(
              color: borderColor ?? Colors.transparent,
              width: 1,
            ),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: child,
        ),
      ),
    );
  }
}

class GoldButton extends StatelessWidget {
  const GoldButton({
    super.key,
    this.onPressed,
    this.child,
    this.label,
    this.icon,
    this.height = 48,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
  }) : assert(child != null || label != null || icon != null);

  final VoidCallback? onPressed;
  final Widget? child;
  final String? label;
  final IconData? icon;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final content = child ??
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16),
              const SizedBox(width: 8),
            ],
            if (label != null)
              Text(
                label!,
                style: atCaps(12, color: C.obsidian, spacing: 1.6),
              ),
          ],
        );

    return SizedBox(
      height: height,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          padding: padding,
          backgroundColor: AT.gold,
          foregroundColor: C.obsidian,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
        ),
        child: DefaultTextStyle(
          style: atCaps(12, color: C.obsidian, spacing: 1.6),
          child: content,
        ),
      ),
    );
  }
}

class GhostButton extends StatelessWidget {
  const GhostButton({
    super.key,
    this.onPressed,
    this.child,
    this.label,
    this.icon,
    this.height = 48,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
  }) : assert(child != null || label != null || icon != null);

  final VoidCallback? onPressed;
  final Widget? child;
  final String? label;
  final IconData? icon;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final content = child ??
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16),
              const SizedBox(width: 8),
            ],
            if (label != null)
              Text(
                label!,
                style: atCaps(12, color: AT.gold, spacing: 1.6),
              ),
          ],
        );

    return SizedBox(
      height: height,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: padding,
          foregroundColor: AT.gold,
          side: const BorderSide(color: AT.gold, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: DefaultTextStyle(
          style: atCaps(12, color: AT.gold, spacing: 1.6),
          child: content,
        ),
      ),
    );
  }
}

class HoldToBegin extends StatefulWidget {
  const HoldToBegin({
    super.key,
    required this.onCompleted,
    this.size = 92,
  });

  final VoidCallback onCompleted;
  final double size;

  @override
  State<HoldToBegin> createState() => _HoldToBeginState();
}

class _HoldToBeginState extends State<HoldToBegin> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPressStart: (_) {
        setState(() => _pressed = true);
      },
      onLongPressEnd: (_) {
        setState(() => _pressed = false);
        widget.onCompleted();
      },
      onLongPressCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: _pressed ? AT.foil : null,
          border: Border.all(color: AT.goldA(0.55), width: 1.2),
          color: _pressed ? null : C.surface,
          boxShadow: [
            BoxShadow(
              color: AT.goldA(0.18),
              blurRadius: _pressed ? 28 : 18,
              spreadRadius: 0,
            ),
          ],
        ),
        child: Center(
          child: Text(
            'HOLD',
            style: atCaps(9, color: AT.gold, spacing: 2.5),
          ),
        ),
      ),
    );
  }
}

class Diamond extends StatelessWidget {
  const Diamond({
    super.key,
    this.size = 4,
    this.color = AT.gold,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _DiamondPainter(color),
    );
  }
}

class Hairline extends StatelessWidget {
  const Hairline({
    super.key,
    this.alpha = 1,
    this.color,
    this.height = 1,
  });

  final double alpha;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      color: (color ?? AT.gold).withValues(alpha: alpha.clamp(0.0, 1.0)),
    );
  }
}

class OrnamentRule extends StatelessWidget {
  const OrnamentRule({
    super.key,
    this.alpha = 1,
  });

  final double alpha;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 1,
            color: AT.gold.withValues(alpha: alpha.clamp(0.0, 1.0)),
          ),
        ),
        const SizedBox(width: 10),
        const Icon(Icons.star, size: 8, color: AT.gold),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 1,
            color: AT.gold.withValues(alpha: alpha.clamp(0.0, 1.0)),
          ),
        ),
      ],
    );
  }
}

class EngravedStat extends StatelessWidget {
  const EngravedStat({
    super.key,
    required this.value,
    this.label,
    this.color = AT.goldLight,
    this.align = CrossAxisAlignment.start,
    this.size = 18,
  });

  final String value;
  final String? label;
  final Color color;
  final CrossAxisAlignment align;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        Text(
          value,
          style: atSerif(size, color: color, letterSpacing: 0.4),
        ),
        if (label != null && label!.isNotEmpty)
          Text(
            label!,
            style: atCaps(8, color: color.withValues(alpha: 0.82), spacing: 2),
          ),
      ],
    );
  }
}

class CountUp extends StatefulWidget {
  const CountUp({
    super.key,
    required this.value,
    this.duration = const Duration(milliseconds: 650),
    this.style,
    this.decimals = 0,
    this.prefix = '',
    this.suffix = '',
    this.format,
  });

  final num value;
  final Duration duration;
  final TextStyle? style;
  final int decimals;
  final String prefix;
  final String suffix;
  final String Function(double)? format;

  @override
  State<CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<CountUp> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _animation = Tween<double>(begin: 0, end: widget.value.toDouble())
        .chain(
          CurveTween(curve: Curves.easeOutCubic),
        )
        .animate(_controller);
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant CountUp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _animation = Tween<double>(begin: 0, end: widget.value.toDouble())
          .chain(
            CurveTween(curve: Curves.easeOutCubic),
          )
          .animate(_controller);
      _controller.reset();
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (_, __) {
        final v = _animation.value;
        final text = widget.format != null
            ? widget.format!(v)
            : (widget.decimals > 0
                ? v.toStringAsFixed(widget.decimals)
                : v.toStringAsFixed(0));
        return Text(
          '${widget.prefix}$text${widget.suffix}',
          style: widget.style ?? atSerif(18, color: AT.goldLight),
        );
      },
    );
  }
}

class _DiamondPainter extends CustomPainter {
  const _DiamondPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(0, size.height / 2)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DiamondPainter oldDelegate) =>
      oldDelegate.color != color;
}

class GuillochePainter extends CustomPainter {
  const GuillochePainter({
    this.color = AT.gold,
    this.opacity = 1,
    this.layers = 12,
    this.lobes = 8,
    this.cx = 0.5,
    this.cy = 0.5,
  });

  final Color color;
  final double opacity;
  final int layers;
  final int lobes;
  final double cx;
  final double cy;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: opacity.clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (var i = 0; i < layers; i++) {
      final offset = i * 3.6;
      final rect = Rect.fromCenter(
        center: Offset(size.width * cx, size.height * cy),
        width: size.width - offset,
        height: size.height - offset,
      );
      canvas.drawArc(rect, 0, math.pi * 2, false, paint);
      for (var j = 0; j < lobes; j++) {
        final start = (math.pi * 2 * j / lobes) + (i * 0.09);
        canvas.drawArc(rect, start, 0.4, false, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant GuillochePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.opacity != opacity ||
      oldDelegate.layers != layers ||
      oldDelegate.lobes != lobes ||
      oldDelegate.cx != cx ||
      oldDelegate.cy != cy;
}

class CornerBracketsPainter extends CustomPainter {
  const CornerBracketsPainter({
    this.color = AT.gold,
    this.alpha = 1,
    this.inset = 10,
    this.length = 18,
  });

  final Color color;
  final double alpha;
  final double inset;
  final double length;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: alpha.clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final p1 = Offset(inset, inset);
    final p2 = Offset(size.width - inset, inset);
    final p3 = Offset(inset, size.height - inset);
    final p4 = Offset(size.width - inset, size.height - inset);

    canvas.drawLine(p1, Offset(inset, inset + length), paint);
    canvas.drawLine(p1, Offset(inset + length, inset), paint);
    canvas.drawLine(p2, Offset(size.width - inset, inset + length), paint);
    canvas.drawLine(p2, Offset(size.width - inset - length, inset), paint);
    canvas.drawLine(p3, Offset(inset, size.height - inset - length), paint);
    canvas.drawLine(p3, Offset(inset + length, size.height - inset), paint);
    canvas.drawLine(
        p4, Offset(size.width - inset, size.height - inset - length), paint);
    canvas.drawLine(
        p4, Offset(size.width - inset - length, size.height - inset), paint);
  }

  @override
  bool shouldRepaint(covariant CornerBracketsPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.alpha != alpha ||
      oldDelegate.inset != inset ||
      oldDelegate.length != length;
}
