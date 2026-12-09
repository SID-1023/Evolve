import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data.dart';
import '../core/exercise_demo.dart';
import '../core/exercise_gif.dart';

// ============================================================
// EVOLVE — WORKOUTS  ·  "FIELD NOTES"  (paper edition)
//
// Same logic as "The Atelier" — only the visual layer changed:
// warm paper, ink, tape, stamps, pencil hatching.
//
// Self-contained styling. It no longer needs core/atelier.dart
// or core/theme.dart. It still needs:
//   core/data.dart          → routinesProvider, historyProvider, Routine,
//                             PlannedEx, SetLog, Session, Exercise, exercises,
//                             exById, lastPerformance(), fmtKg(), fmtMin()
//   core/exercise_demo.dart → liveApiExerciseProvider, ApiExercise
//   core/exercise_gif.dart  → ExerciseGifImage
//
// Public API unchanged: WorkoutsScreen, LiveWorkout(routine: ...)
//
// Performance notes kept from the original:
//   • Routine list shows NO GIFs; one GIF at a time, small decode
//   • Rest timer ticks through a ValueNotifier (only the dock rebuilds)
//   • Set rows own their controllers
//   • Lazy builders, no infinite animations
// ============================================================

// ---------------- Palette ----------------
class _P {
  static const paper = Color(0xFFF4EDE0);
  static const paperDeep = Color(0xFFEADFCB);
  static const sheet = Color(0xFFFBF7EE);
  static const ink = Color(0xFF2B2A28);
  static const inkSoft = Color(0xFF5F5A50);
  static const rule = Color(0xFFD3C7B0);
  static const blue = Color(0xFF2F4B6E);
  static const red = Color(0xFFB3402F);
  static const yellow = Color(0xFFF3DB7C);
  static const brown = Color(0xFF6B4A00);
  static const green = Color(0xFF4F7A45);
  static const amber = Color(0xFF9A6A12);
  static const shadow = Color(0x243B2F1A);
}

const _serifFallback = ['Georgia', 'Noto Serif', 'serif'];

TextStyle _serif(
  double size, {
  FontWeight weight = FontWeight.w500,
  FontStyle style = FontStyle.normal,
  Color color = _P.ink,
  double height = 1.15,
  double spacing = 0,
}) =>
    TextStyle(
      fontFamily: 'serif',
      fontFamilyFallback: _serifFallback,
      fontSize: size,
      fontWeight: weight,
      fontStyle: style,
      color: color,
      height: height,
      letterSpacing: spacing,
    );

TextStyle _caps(
  double size, {
  Color color = _P.inkSoft,
  double spacing = 2,
  FontWeight weight = FontWeight.w700,
}) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
    );

TextStyle _body(
  double size, {
  Color color = _P.ink,
  FontWeight weight = FontWeight.w500,
  double height = 1.4,
}) =>
    TextStyle(
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
    );

TextStyle _num(double size, {Color color = _P.ink}) => TextStyle(
      fontFamily: 'serif',
      fontFamilyFallback: _serifFallback,
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

const _romans = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];
String _roman(int i) => i < _romans.length ? _romans[i] : '${i + 1}';
String _two(int n) => n.toString().padLeft(2, '0');

// ============================================================
// SHARED HELPERS
// ============================================================

Future<T?> _showAnimatedDialog<T>(
  BuildContext context, {
  required String label,
  required WidgetBuilder builder,
  bool dismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: label,
    barrierColor: const Color(0xAA2B2A28),
    transitionDuration: const Duration(milliseconds: 280),
    transitionBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (context, _, __) => builder(context),
  );
}

Route<void> _liveWorkoutRoute(Routine routine) {
  return PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (_, __, ___) => LiveWorkout(routine: routine),
    transitionsBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Unique muscle groups used by a routine, in order of appearance.
List<String> _focusOf(Routine routine) {
  final out = <String>[];
  for (final item in routine.items) {
    final muscle = exerciseMuscleForPlanned(item);
    if (muscle.isNotEmpty && !out.contains(muscle)) {
      out.add(muscle);
    }
  }
  return out;
}

String _capitalize(String value) {
  if (value.isEmpty) return value;
  return value
      .split(' ')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

// ============================================================
// PAPER PIECES
// ============================================================

/// Warm paper gradient with a static grain layer.
class _PaperBackground extends StatelessWidget {
  final Widget child;

  const _PaperBackground({required this.child});

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle.merge(
      style: const TextStyle(color: _P.ink),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_P.paper, _P.paperDeep],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _GrainPainter()),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final p = Paint();
    for (var i = 0; i < 700; i++) {
      final dark = rnd.nextBool();
      p.color = (dark ? const Color(0xFF8B7355) : Colors.white)
          .withValues(alpha: 0.05 + rnd.nextDouble() * 0.05);
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        0.6 + rnd.nextDouble() * 0.6,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GrainPainter old) => false;
}

/// A sheet of paper: soft drop shadow + stacked-page edge,
/// optional ruled lines and optional strips of tape on top.
class _Sheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool ruled;
  final bool tape;
  final Color color;
  final Color? borderColor;
  final VoidCallback? onTap;

  const _Sheet({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 14,
    this.ruled = false,
    this.tape = false,
    this.color = _P.sheet,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? _P.rule.withValues(alpha: 0.85),
          width: borderColor == null ? 1 : 1.4,
        ),
        boxShadow: const [
          BoxShadow(color: _P.shadow, blurRadius: 14, offset: Offset(0, 6)),
          BoxShadow(color: Color(0xFFE3D8C1), offset: Offset(3, 4)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          children: [
            if (ruled)
              const Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _RuledPainter()),
                ),
              ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );

    Widget out = card;

    if (tape) {
      out = Stack(
        clipBehavior: Clip.none,
        children: [
          card,
          const Positioned(top: -9, left: 26, child: _Tape(angle: -0.08)),
          const Positioned(top: -9, right: 26, child: _Tape(angle: 0.06)),
        ],
      );
    }

    if (onTap != null) {
      out = _Pressable(onTap: onTap, scale: 0.985, child: out);
    }
    return out;
  }
}

class _Tape extends StatelessWidget {
  final double angle;

  const _Tape({required this.angle});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 62,
        height: 20,
        decoration: BoxDecoration(
          color: _P.yellow.withValues(alpha: 0.78),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }
}

class _RuledPainter extends CustomPainter {
  const _RuledPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..strokeWidth = 0.8
      ..color = _P.blue.withValues(alpha: 0.10);
    for (var y = 40.0; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(covariant _RuledPainter old) => false;
}

class _DashedRule extends StatelessWidget {
  final double alpha;

  const _DashedRule({this.alpha = 0.6});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter(alpha)),
    );
  }
}

class _DashPainter extends CustomPainter {
  final double alpha;

  const _DashPainter(this.alpha);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..strokeWidth = 1
      ..color = _P.inkSoft.withValues(alpha: alpha * 0.5);
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
          Offset(x, 0), Offset(math.min(x + 3.5, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.alpha != alpha;
}

class _VDash extends StatelessWidget {
  const _VDash();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 1,
      child: CustomPaint(painter: _VDashPainter()),
    );
  }
}

class _VDashPainter extends CustomPainter {
  const _VDashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..strokeWidth = 1
      ..color = _P.inkSoft.withValues(alpha: 0.3);
    for (var y = 0.0; y < size.height; y += 6) {
      canvas.drawLine(
          Offset(0.5, y), Offset(0.5, math.min(y + 3, size.height)), p);
    }
  }

  @override
  bool shouldRepaint(covariant _VDashPainter old) => false;
}

/// Hand-drawn style wavy underline.
class _ScribblePainter extends CustomPainter {
  const _ScribblePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, 4);
    var i = 0;
    for (var x = 0.0; x < size.width; x += 10) {
      path.quadraticBezierTo(x + 5, i.isEven ? 0 : 8, x + 10, 4);
      i++;
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = _P.blue.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant _ScribblePainter old) => false;
}

class _Scribble extends StatelessWidget {
  const _Scribble();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 90,
      height: 8,
      child: CustomPaint(painter: _ScribblePainter()),
    );
  }
}

/// Outlined (pen-traced) numeral.
Widget _outlineNum(String text, double size, {double alpha = 0.7}) {
  return Text(
    text,
    style: TextStyle(
      fontFamily: 'serif',
      fontFamilyFallback: _serifFallback,
      fontSize: size,
      fontWeight: FontWeight.w700,
      height: 1,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _P.red.withValues(alpha: alpha),
    ),
  );
}

class _Pressable extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;
  final double scale;

  const _Pressable(
      {required this.onTap, required this.child, this.scale = 0.96});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _Reveal extends StatefulWidget {
  final Widget child;
  final bool animate;
  final Duration delay;

  const _Reveal({
    super.key,
    required this.child,
    this.animate = true,
    this.delay = Duration.zero,
  });

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.animate) {
      _c.value = 1;
      return;
    }
    Future<void>.delayed(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
              offset: Offset(0, 18 * (1 - t)), child: child),
        );
      },
    );
  }
}

/// Smoothly collapses its child to zero height when not [visible].
class _Collapse extends StatelessWidget {
  final bool visible;
  final Widget child;

  const _Collapse({required this.visible, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: visible ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOutCubic,
      child: child,
      builder: (context, t, child) {
        if (t >= 1) return child!;
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: t,
            child: Opacity(opacity: t, child: child),
          ),
        );
      },
    );
  }
}

class _CountUp extends StatelessWidget {
  final double value;
  final TextStyle style;
  final String Function(double)? format;

  const _CountUp({required this.value, required this.style, this.format});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
          format != null ? format!(v) : v.round().toString(),
          style: style),
    );
  }
}

/// Primary (red stamp) or ghost (inked outline) button.
class _PaperButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool ghost;
  final double height;

  const _PaperButton({
    required this.label,
    this.icon,
    required this.onPressed,
    this.ghost = false,
    this.height = 54,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = ghost
        ? (enabled ? _P.ink : _P.inkSoft.withValues(alpha: 0.5))
        : (enabled ? Colors.white : _P.inkSoft);
    final bg = ghost
        ? Colors.transparent
        : (enabled ? _P.red : _P.rule.withValues(alpha: 0.7));

    final leading = icon == Icons.arrow_back_rounded;

    final text = Text(
      label.toUpperCase(),
      style: _caps(12, color: fg, spacing: 2, weight: FontWeight.w800),
    );

    return _Pressable(
      onTap: onPressed,
      scale: 0.97,
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: ghost
              ? Border.all(
                  color: enabled ? _P.ink.withValues(alpha: 0.7) : _P.rule,
                  width: 1.3)
              : null,
          boxShadow: !ghost && enabled
              ? const [
                  BoxShadow(
                      color: _P.shadow, blurRadius: 8, offset: Offset(0, 4)),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null && leading) ...[
              Icon(icon, color: fg, size: 18),
              const SizedBox(width: 8),
            ],
            text,
            if (icon != null && !leading) ...[
              const SizedBox(width: 8),
              Icon(icon, color: fg, size: 18),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionTag extends StatelessWidget {
  final String text;
  final Color color;

  const _SectionTag(this.text, {this.color = _P.red});

  @override
  Widget build(BuildContext context) =>
      Text(text, style: _caps(10, color: color, spacing: 2.8));
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 38,
        height: 3,
        decoration: BoxDecoration(
          color: _P.ink.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final double size;

  const _Stat({required this.value, required this.label, this.size = 30});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: _serif(size, weight: FontWeight.w700, height: 1)),
        const SizedBox(height: 6),
        Text(label.toUpperCase(), style: _caps(8, spacing: 1.8)),
      ],
    );
  }
}

InputDecoration _inputDeco(String hint, IconData icon) {
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: _body(14, color: _P.inkSoft.withValues(alpha: 0.7)),
    prefixIcon: Icon(icon, color: _P.inkSoft, size: 20),
    filled: true,
    fillColor: _P.paper,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
    border: border(_P.rule),
    enabledBorder: border(_P.rule),
    focusedBorder: border(_P.blue, 1.6),
  );
}

// ============================================================
// WORKOUTS SCREEN — THE COLLECTION
// ============================================================

class WorkoutsScreen extends ConsumerStatefulWidget {
  const WorkoutsScreen({super.key});

  @override
  ConsumerState<WorkoutsScreen> createState() => _WorkoutsState();
}

class _WorkoutsState extends ConsumerState<WorkoutsScreen> {
  final Set<String> _removing = <String>{};
  bool _fabExtended = true;

  Future<void> _deleteRoutine(Routine routine) async {
    HapticFeedback.selectionClick();

    final confirmed = await _showAnimatedDialog<bool>(
      context,
      label: 'Remove routine',
      builder: (dialogContext) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Material(
            color: Colors.transparent,
            child: _Sheet(
              ruled: true,
              tape: true,
              radius: 10,
              padding: const EdgeInsets.fromLTRB(24, 30, 24, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionTag('REMOVE ROUTINE'),
                  const SizedBox(height: 12),
                  Text('Remove "${routine.name}"?',
                      style: _serif(26, height: 1.15, weight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Text(
                    'It will be taken out of your collection. Your logged history stays safe.',
                    style: _body(13, color: _P.inkSoft, height: 1.5),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: _PaperButton(
                          label: 'Keep',
                          ghost: true,
                          height: 48,
                          onPressed: () => Navigator.pop(dialogContext, false),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _PaperButton(
                          label: 'Remove',
                          height: 48,
                          onPressed: () => Navigator.pop(dialogContext, true),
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

    if (confirmed != true || !mounted) return;

    HapticFeedback.mediumImpact();
    setState(() => _removing.add(routine.id));
    await Future<void>.delayed(const Duration(milliseconds: 340));
    if (!mounted) return;

    final removed =
        await ref.read(routinesProvider.notifier).remove(routine.id);
    if (!mounted) return;
    setState(() => _removing.remove(routine.id));
    if (!removed) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('The routine could not be removed from local storage.'),
          ),
        );
    }
  }

  void _openNewRoutine([Routine? routine]) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _P.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _NewRoutine(routine: routine),
    );
  }

  bool _onScroll(UserScrollNotification n) {
    if (n.direction == ScrollDirection.forward && !_fabExtended) {
      setState(() => _fabExtended = true);
    } else if (n.direction == ScrollDirection.reverse && _fabExtended) {
      setState(() => _fabExtended = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final routines = ref.watch(routinesProvider);

    final totalExercises =
        routines.fold<int>(0, (sum, r) => sum + r.items.length);
    final totalSets = routines.fold<int>(0, (sum, r) => sum + r.totalSets);

    final count = routines.isEmpty ? 1 : routines.length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: _PaperBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: _NewFab(
            extended: _fabExtended,
            onTap: _openNewRoutine,
          ),
          body: NotificationListener<UserScrollNotification>(
            onNotification: _onScroll,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 120),
              physics: const BouncingScrollPhysics(),
              itemCount: count + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _CollectionHeader(
                    routines: routines.length,
                    exercises: totalExercises,
                    sets: totalSets,
                  );
                }

                if (routines.isEmpty) return const _EmptyCollection();

                final routine = routines[index - 1];

                return _Reveal(
                  key: ValueKey('routine-${routine.id}'),
                  animate: index <= 4,
                  delay: Duration(milliseconds: 70 * index),
                  child: _Collapse(
                    visible: !_removing.contains(routine.id),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 18),
                      child: RepaintBoundary(
                        child: _RoutinePlate(
                          routine: routine,
                          index: index - 1,
                          onOpen: () {
                            HapticFeedback.selectionClick();
                            Navigator.push(context, _liveWorkoutRoute(routine));
                          },
                          onEdit: () => _openNewRoutine(routine),
                          onDelete: () => _deleteRoutine(routine),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NewFab extends StatelessWidget {
  final bool extended;
  final VoidCallback onTap;

  const _NewFab({required this.extended, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        height: 56,
        padding: EdgeInsets.symmetric(horizontal: extended ? 22 : 16),
        decoration: BoxDecoration(
          color: _P.red,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          boxShadow: const [
            BoxShadow(color: _P.shadow, blurRadius: 12, offset: Offset(0, 6)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.edit_rounded, color: Colors.white, size: 20),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: extended
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        'COMPOSE',
                        style: _caps(12,
                            color: Colors.white,
                            spacing: 2.2,
                            weight: FontWeight.w800),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollectionHeader extends StatelessWidget {
  final int routines;
  final int exercises;
  final int sets;

  const _CollectionHeader({
    required this.routines,
    required this.exercises,
    required this.sets,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTag('FIELD NOTES  ·  WORKOUTS'),
          const SizedBox(height: 8),
          Text('Collection',
              style: _serif(48, height: 1.0, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          const _Scribble(),
          const SizedBox(height: 12),
          Text(
            'Crafted routines. Disciplined progress.',
            style: _serif(15, style: FontStyle.italic, color: _P.inkSoft),
          ),
          const SizedBox(height: 22),
          _Sheet(
            radius: 16,
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: Center(
                      child: _Stat(value: _two(routines), label: 'routines'),
                    ),
                  ),
                  const _VDash(),
                  Expanded(
                    child: Center(
                      child: _Stat(value: _two(exercises), label: 'exercises'),
                    ),
                  ),
                  const _VDash(),
                  Expanded(
                    child: Center(
                      child: _Stat(value: _two(sets), label: 'total sets'),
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

class _EmptyCollection extends StatelessWidget {
  const _EmptyCollection();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _Sheet(
        ruled: true,
        tape: true,
        radius: 10,
        padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 24),
        child: Center(
          child: Column(
            children: [
              const Icon(Icons.edit_note_rounded, color: _P.blue, size: 34),
              const SizedBox(height: 14),
              Text('A blank page', style: _serif(26, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(
                'Compose your first routine to begin your collection.',
                textAlign: TextAlign.center,
                style: _body(12, color: _P.inkSoft, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------
// Routine plate (paper sheet)
// ------------------------------------------------------------

class _RoutinePlate extends StatelessWidget {
  final Routine routine;
  final int index;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _RoutinePlate({
    required this.routine,
    required this.index,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final items = routine.items;
    final minutes = (routine.totalSets * 2.5).round() + 5;
    final shown = math.min(4, items.length);
    final extra = items.length - shown;
    final focus = _focusOf(routine);

    return _Sheet(
      ruled: true,
      tape: true,
      radius: 10,
      padding: const EdgeInsets.fromLTRB(22, 26, 12, 20),
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _outlineNum(_two(index + 1), 50),
              const SizedBox(width: 16),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        routine.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _serif(26, weight: FontWeight.w700, height: 1.1),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${items.length} exercises  ·  ${routine.totalSets} sets  ·  ~$minutes min',
                        style: _body(11, color: _P.inkSoft),
                      ),
                    ],
                  ),
                ),
              ),
              if (isCustomRoutineId(routine.id)) ...[
                IconButton(
                  tooltip: 'Edit routine',
                  icon: const Icon(Icons.edit_outlined,
                      color: _P.inkSoft, size: 19),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'Remove routine',
                  icon: const Icon(Icons.close_rounded,
                      color: _P.inkSoft, size: 20),
                  onPressed: onDelete,
                ),
              ],
            ],
          ),
          if (routine.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                routine.description,
                style: _body(12, color: _P.inkSoft, height: 1.45),
              ),
            ),
          ],
          if (focus.isNotEmpty) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < math.min(4, focus.length); i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border:
                            Border.all(color: _P.blue.withValues(alpha: 0.55)),
                      ),
                      child: Text(focus[i].toUpperCase(),
                          style: _caps(9, color: _P.blue, spacing: 1.6)),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.only(right: 10),
            child: _DashedRule(),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < shown; i++)
            Padding(
              padding: const EdgeInsets.only(right: 10, top: 7, bottom: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    child: Text(
                      _roman(i),
                      style: _serif(13,
                          color: _P.red,
                          style: FontStyle.italic,
                          weight: FontWeight.w700,
                          spacing: 0.4),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      exerciseNameForPlanned(items[i]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _body(14, weight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${items[i].sets} × ${items[i].reps}',
                    style: _serif(14, color: _P.inkSoft),
                  ),
                ],
              ),
            ),
          if (extra > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 32),
              child: Text('+ $extra more', style: _body(11, color: _P.inkSoft)),
            ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SETS PROFILE', style: _caps(8, spacing: 2.2)),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 34,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _SetsProfilePainter(
                            sets: [for (final i in items) i.sets],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: _P.red,
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.4), width: 1.2),
                    boxShadow: const [
                      BoxShadow(
                          color: _P.shadow,
                          blurRadius: 6,
                          offset: Offset(0, 3)),
                    ],
                  ),
                  child: const Icon(Icons.arrow_forward_rounded,
                      color: Colors.white, size: 22),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SetsProfilePainter extends CustomPainter {
  final List<int> sets;

  const _SetsProfilePainter({required this.sets});

  @override
  void paint(Canvas canvas, Size size) {
    if (sets.isEmpty) return;

    final maxSets = sets.fold<int>(1, math.max);
    const barW = 9.0;
    const gap = 6.0;

    // Pencil baseline
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      Paint()
        ..strokeWidth = 1
        ..color = _P.ink.withValues(alpha: 0.45),
    );

    var x = 0.0;
    for (var i = 0; i < sets.length; i++) {
      if (x + barW > size.width) break;

      final h = math.max(6.0, (size.height - 3) * sets[i] / maxSets);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, size.height - 1 - h, barW, h),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      );

      canvas.drawRRect(rect, Paint()..color = _P.blue);

      // Pencil hatching
      canvas.save();
      canvas.clipRRect(rect);
      final hatch = Paint()
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.28);
      for (var y = size.height; y > size.height - h - barW; y -= 5) {
        canvas.drawLine(Offset(x, y), Offset(x + barW, y - barW), hatch);
      }
      canvas.restore();

      x += barW + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _SetsProfilePainter old) => old.sets != sets;
}

// ============================================================
// COMPOSE A ROUTINE
// ============================================================

class _NewRoutine extends ConsumerStatefulWidget {
  final Routine? routine;

  const _NewRoutine({this.routine});

  @override
  ConsumerState<_NewRoutine> createState() => _NewRoutineState();
}

class _RoutineExerciseDraft {
  final String id;
  final String name;
  final List<String> targetMuscles;
  final String? equipment;
  int sets;
  int reps;

  _RoutineExerciseDraft({
    required this.id,
    required this.name,
    required this.targetMuscles,
    required this.equipment,
    this.sets = 3,
    this.reps = 10,
  });
}

class _NewRoutineState extends ConsumerState<_NewRoutine> {
  late final TextEditingController name;
  late final TextEditingController description;
  final search = TextEditingController();
  final List<_RoutineExerciseDraft> picked = [];
  Timer? _searchDebounce;

  String _query = '';
  String _muscle = 'All';
  String _equipment = 'All';
  String? _saveError;
  bool _saving = false;

  static const _muscleOptions = [
    'All',
    'Chest',
    'Back',
    'Shoulders',
    'Arms',
    'Legs',
    'Core',
    'Cardio',
  ];

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.routine?.name ?? '');
    description =
        TextEditingController(text: widget.routine?.description ?? '');

    for (final planned in widget.routine?.items ?? const <PlannedEx>[]) {
      final local = exById[planned.id];
      picked.add(
        _RoutineExerciseDraft(
          id: planned.id,
          name: local?.name ?? planned.exerciseName ?? planned.id,
          targetMuscles: local == null ? planned.targetMuscles : [local.muscle],
          equipment: local?.equipment ?? planned.equipment,
          sets: planned.sets,
          reps: planned.reps,
        ),
      );
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    name.dispose();
    description.dispose();
    search.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _query = value.trim();
    _searchDebounce?.cancel();
    setState(() {});

    final catalog = ref.read(apiExerciseCatalogProvider);
    if (_query.length < 2) {
      if (catalog.searchQuery.isNotEmpty) {
        ref.read(apiExerciseCatalogProvider.notifier).clearSearch();
      }
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted && _query.length >= 2) {
        ref.read(apiExerciseCatalogProvider.notifier).search(_query);
      }
    });
  }

  Future<void> _saveRoutine() async {
    if (picked.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final routineName =
        name.text.trim().isEmpty ? 'Custom Routine' : name.text.trim();
    final routine = Routine(
      widget.routine?.id ?? newCustomRoutineId(ref.read(routinesProvider)),
      routineName,
      [
        for (final item in picked)
          PlannedEx(
            item.id,
            item.sets,
            item.reps,
            exerciseName: item.name,
            targetMuscles: item.targetMuscles,
            equipment: item.equipment,
          ),
      ],
      description: description.text.trim(),
    );

    final routines = ref.read(routinesProvider.notifier);
    final saved = widget.routine == null
        ? await routines.add(routine)
        : await routines.updateRoutine(routine);
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _saveError =
            'A routine with that name already exists, or it could not be saved.';
      });
      return;
    }

    HapticFeedback.mediumImpact();

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
              '"$routineName" ${widget.routine == null ? 'added to' : 'updated in'} your collection.',
              style: _body(13, color: _P.sheet)),
          backgroundColor: _P.ink,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
  }

  void _toggleLocal(Exercise exercise) {
    HapticFeedback.selectionClick();
    setState(() {
      final index = picked.indexWhere((item) => item.id == exercise.id);
      if (index >= 0) {
        picked.removeAt(index);
      } else {
        picked.add(
          _RoutineExerciseDraft(
            id: exercise.id,
            name: exercise.name,
            targetMuscles: [exercise.muscle],
            equipment: exercise.equipment,
          ),
        );
      }
    });
  }

  void _toggleApi(ApiExercise exercise) {
    HapticFeedback.selectionClick();
    final id = apiExerciseRoutineId(exercise.id);
    setState(() {
      final index = picked.indexWhere((item) => item.id == id);
      if (index >= 0) {
        picked.removeAt(index);
      } else {
        picked.add(
          _RoutineExerciseDraft(
            id: id,
            name: exercise.name,
            targetMuscles: exercise.targetMuscles,
            equipment:
                exercise.equipments.isEmpty ? null : exercise.equipments.first,
          ),
        );
      }
    });
  }

  List<Exercise> _filterLocal() {
    final query = _query.toLowerCase();
    return exercises.where((exercise) {
      if (_muscle != 'All' && exercise.muscle != _muscle) return false;
      if (_equipment != 'All' &&
          exercise.equipment.toLowerCase() != _equipment.toLowerCase()) {
        return false;
      }
      if (query.isEmpty) return true;
      return exercise.name.toLowerCase().contains(query) ||
          exercise.muscle.toLowerCase().contains(query) ||
          exercise.equipment.toLowerCase().contains(query);
    }).toList();
  }

  List<ApiExercise> _filterApi(List<ApiExercise> source) {
    final query = _query.toLowerCase();
    return source.where((exercise) {
      if (_muscle != 'All' && !apiExerciseMatchesMuscle(exercise, _muscle)) {
        return false;
      }
      if (_equipment != 'All' &&
          !exercise.equipments.any(
            (value) => value.toLowerCase() == _equipment.toLowerCase(),
          )) {
        return false;
      }
      if (_query.length >= 2 || query.isEmpty) return true;
      return exercise.name.toLowerCase().contains(query) ||
          exercise.targetMuscles
              .any((value) => value.toLowerCase().contains(query)) ||
          exercise.secondaryMuscles
              .any((value) => value.toLowerCase().contains(query)) ||
          exercise.equipments
              .any((value) => value.toLowerCase().contains(query));
    }).toList();
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final item = picked.removeAt(oldIndex);
      picked.insert(newIndex, item);
    });
  }

  Widget _miniAdjust({
    required String label,
    required String exerciseName,
    required int value,
    required int min,
    required int max,
    required ValueChanged<int> onChanged,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label.toUpperCase(), style: _caps(7, spacing: 0.8)),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: 'Decrease $label for $exerciseName',
              child: _RoundBtn(
                size: 23,
                icon: Icons.remove_rounded,
                onTap: value > min ? () => onChanged(value - 1) : null,
              ),
            ),
            SizedBox(
              width: 23,
              child: Text('$value',
                  textAlign: TextAlign.center,
                  style: _body(11, weight: FontWeight.w700)),
            ),
            Tooltip(
              message: 'Increase $label for $exerciseName',
              child: _RoundBtn(
                size: 23,
                icon: Icons.add_rounded,
                onTap: value < max ? () => onChanged(value + 1) : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _selectedExercise(_RoutineExerciseDraft item, int index) {
    return Container(
      key: ValueKey(item.id),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 6, 2, 6),
      decoration: BoxDecoration(
        color: _P.sheet,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _P.rule),
      ),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: const Icon(Icons.drag_indicator_rounded,
                color: _P.inkSoft, size: 20),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _body(11, weight: FontWeight.w700)),
          ),
          _miniAdjust(
            label: 'Sets',
            exerciseName: item.name,
            value: item.sets,
            min: 1,
            max: 8,
            onChanged: (value) => setState(() => item.sets = value),
          ),
          const SizedBox(width: 3),
          _miniAdjust(
            label: 'Reps',
            exerciseName: item.name,
            value: item.reps,
            min: 1,
            max: 30,
            onChanged: (value) => setState(() => item.reps = value),
          ),
          IconButton(
            tooltip: 'Remove ${item.name}',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => picked.removeAt(index)),
            icon: const Icon(Icons.close_rounded, size: 18, color: _P.red),
          ),
        ],
      ),
    );
  }

  Widget _apiExerciseTile(ApiExercise exercise) {
    final id = apiExerciseRoutineId(exercise.id);
    final selected = picked.any((item) => item.id == id);
    final muscles = exercise.targetMuscles.isEmpty
        ? exercise.bodyParts
        : exercise.targetMuscles;

    return InkWell(
      onTap: () => _toggleApi(exercise),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 58,
                height: 58,
                child: exercise.gifUrl.isEmpty
                    ? const ColoredBox(
                        color: _P.paper,
                        child: Icon(Icons.fitness_center_rounded,
                            color: _P.inkSoft),
                      )
                    : ExerciseGifImage(
                        url: exercise.gifUrl,
                        width: 58,
                        height: 58,
                        fit: BoxFit.cover,
                        cacheWidth: 116,
                        loadingBuilder: (_) => const ColoredBox(
                          color: _P.paper,
                          child: Center(
                            child: SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: _P.blue,
                              ),
                            ),
                          ),
                        ),
                        errorBuilder: (_, __) => const ColoredBox(
                          color: _P.paper,
                          child: Icon(Icons.image_not_supported_outlined,
                              color: _P.inkSoft),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(exercise.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _body(12,
                          weight: FontWeight.w700,
                          color: selected ? _P.blue : _P.ink)),
                  const SizedBox(height: 3),
                  Text(
                    '${muscles.join(', ')}  ·  ${exercise.equipments.join(', ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _body(10, color: _P.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.add_circle_outline_rounded,
              color: selected ? _P.red : _P.inkSoft,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }

  Widget _localExerciseTile(Exercise exercise) {
    final selected = picked.any((item) => item.id == exercise.id);
    return InkWell(
      onTap: () => _toggleLocal(exercise),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            const SizedBox(
              width: 58,
              height: 58,
              child: ColoredBox(
                color: _P.paper,
                child: Icon(Icons.fitness_center_rounded, color: _P.inkSoft),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(exercise.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _body(12,
                          weight: FontWeight.w700,
                          color: selected ? _P.blue : _P.ink)),
                  const SizedBox(height: 3),
                  Text('${exercise.muscle}  ·  ${exercise.equipment}',
                      style: _body(10, color: _P.inkSoft)),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.add_circle_outline_rounded,
              color: selected ? _P.red : _P.inkSoft,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final catalog = ref.watch(apiExerciseCatalogProvider);
    final searchMode = _query.length >= 2;
    final searchMatchesQuery =
        catalog.searchQuery.trim().toLowerCase() == _query.toLowerCase();
    final apiSource = searchMode
        ? searchMatchesQuery
            ? catalog.searchResults
            : const <ApiExercise>[]
        : catalog.exercises;
    final apiExercises = _filterApi(apiSource);
    final localExercises = _filterLocal();
    final equipmentOptions = <String>{
      'All',
      for (final exercise in exercises) exercise.equipment,
      for (final exercise in [...catalog.exercises, ...catalog.searchResults])
        ...exercise.equipments,
    }.toList()
      ..sort((a, b) => a == 'All'
          ? -1
          : b == 'All'
              ? 1
              : a.compareTo(b));
    if (_equipment != 'All' && !equipmentOptions.contains(_equipment)) {
      equipmentOptions.add(_equipment);
    }
    final searchPending = searchMode &&
        (_searchDebounce?.isActive == true ||
            catalog.isSearching ||
            !searchMatchesQuery);
    final catalogError = searchMode ? catalog.searchError : catalog.error;
    final hasResults = localExercises.isNotEmpty || apiExercises.isNotEmpty;
    final initialLoading =
        !searchMode && catalog.exercises.isEmpty && catalog.isLoading;

    return DefaultTextStyle.merge(
      style: const TextStyle(color: _P.ink),
      child: Padding(
        padding: EdgeInsets.fromLTRB(22, 14, 22, bottomInset + 18),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.86,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Handle(),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SectionTag(widget.routine == null
                            ? 'NEW ROUTINE'
                            : 'EDIT ROUTINE'),
                        const SizedBox(height: 4),
                        Text(widget.routine == null ? 'Compose' : 'Refine',
                            style: _serif(32,
                                height: 1.05, weight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        const _Scribble(),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: _P.inkSoft),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                cursorColor: _P.blue,
                style: _body(14),
                decoration: _inputDeco(
                    'Routine name (e.g. Upper Body)', Icons.edit_outlined),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: description,
                maxLines: 1,
                cursorColor: _P.blue,
                style: _body(13),
                decoration:
                    _inputDeco('Description (optional)', Icons.notes_rounded),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: search,
                onChanged: _onQueryChanged,
                onSubmitted: (value) {
                  final query = value.trim();
                  if (query.length < 2) return;
                  _searchDebounce?.cancel();
                  ref.read(apiExerciseCatalogProvider.notifier).search(query);
                },
                textInputAction: TextInputAction.search,
                cursorColor: _P.blue,
                style: _body(14),
                decoration:
                    _inputDeco('Search all exercises', Icons.search_rounded),
              ),
              if (searchPending)
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    color: _P.blue,
                    backgroundColor: _P.rule,
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _muscle,
                      isExpanded: true,
                      decoration:
                          _inputDeco('Muscle group', Icons.tune_rounded),
                      items: [
                        for (final value in _muscleOptions)
                          DropdownMenuItem(value: value, child: Text(value)),
                      ],
                      onChanged: (value) =>
                          setState(() => _muscle = value ?? 'All'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _equipment,
                      isExpanded: true,
                      decoration: _inputDeco('Equipment', Icons.build_rounded),
                      items: [
                        for (final value in equipmentOptions)
                          DropdownMenuItem(
                            value: value,
                            child: Text(value, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _equipment = value ?? 'All'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${localExercises.length + apiExercises.length} FOUND',
                      style: _caps(9, spacing: 2.2)),
                  Text('${picked.length} SELECTED',
                      style: _caps(9, color: _P.red, spacing: 2.2)),
                ],
              ),
              if (picked.isNotEmpty) ...[
                const SizedBox(height: 6),
                SizedBox(
                  height: math.min(190.0, picked.length * 69.0),
                  child: ReorderableListView.builder(
                    itemCount: picked.length,
                    onReorder: _reorder,
                    buildDefaultDragHandles: false,
                    itemBuilder: (context, index) =>
                        _selectedExercise(picked[index], index),
                  ),
                ),
              ],
              const SizedBox(height: 5),
              const _DashedRule(),
              Expanded(
                child: catalogError != null && !hasResults
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.cloud_off_rounded,
                                color: _P.red, size: 30),
                            const SizedBox(height: 8),
                            Text(catalogError,
                                textAlign: TextAlign.center,
                                style: _body(12, color: _P.inkSoft)),
                            const SizedBox(height: 10),
                            _PaperButton(
                              label: 'Retry',
                              icon: Icons.refresh_rounded,
                              onPressed: () {
                                if (searchMode) {
                                  ref
                                      .read(apiExerciseCatalogProvider.notifier)
                                      .search(_query);
                                } else {
                                  ref
                                      .read(apiExerciseCatalogProvider.notifier)
                                      .loadFirstPage();
                                }
                              },
                            ),
                          ],
                        ),
                      )
                    : initialLoading || (searchPending && !hasResults)
                        ? const Center(
                            child: CircularProgressIndicator(
                                color: _P.blue, strokeWidth: 2),
                          )
                        : !hasResults && !searchMode && catalog.isLoadingMore
                            ? const Center(
                                child: CircularProgressIndicator(
                                    color: _P.blue, strokeWidth: 2),
                              )
                            : !hasResults && !searchMode && catalog.hasNextPage
                                ? Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'No loaded exercises match these filters yet.',
                                          textAlign: TextAlign.center,
                                          style: _body(
                                            12,
                                            color: _P.inkSoft,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        OutlinedButton.icon(
                                          onPressed: () => ref
                                              .read(apiExerciseCatalogProvider
                                                  .notifier)
                                              .loadNextPage(),
                                          icon: const Icon(
                                              Icons.expand_more_rounded),
                                          label: const Text('Load more'),
                                        ),
                                      ],
                                    ),
                                  )
                                : !hasResults
                                    ? Center(
                                        child: Text(
                                          _query.isEmpty
                                              ? 'No exercises match these filters.'
                                              : 'No exercises found. Try another search.',
                                          textAlign: TextAlign.center,
                                          style: _body(12, color: _P.inkSoft),
                                        ),
                                      )
                                    : ListView.builder(
                                        itemCount: localExercises.length +
                                            apiExercises.length +
                                            ((searchMode &&
                                                        catalogError != null) ||
                                                    (!searchMode &&
                                                        (catalog.hasNextPage ||
                                                            catalogError !=
                                                                null ||
                                                            catalog
                                                                .isLoadingMore))
                                                ? 1
                                                : 0),
                                        itemBuilder: (context, index) {
                                          if (index < apiExercises.length) {
                                            return _apiExerciseTile(
                                                apiExercises[index]);
                                          }
                                          final localIndex =
                                              index - apiExercises.length;
                                          if (localIndex <
                                              localExercises.length) {
                                            return _localExerciseTile(
                                                localExercises[localIndex]);
                                          }
                                          if (catalog.isLoadingMore ||
                                              catalog.isLoading) {
                                            return const Padding(
                                              padding: EdgeInsets.all(14),
                                              child: Center(
                                                child:
                                                    CircularProgressIndicator(
                                                        color: _P.blue,
                                                        strokeWidth: 2),
                                              ),
                                            );
                                          }
                                          if (catalogError != null) {
                                            return Padding(
                                              padding: const EdgeInsets.all(12),
                                              child: Center(
                                                child: TextButton.icon(
                                                  onPressed: () {
                                                    final notifier = ref.read(
                                                        apiExerciseCatalogProvider
                                                            .notifier);
                                                    if (searchMode) {
                                                      notifier.search(_query);
                                                    } else if (catalog
                                                        .exercises.isEmpty) {
                                                      notifier.loadFirstPage();
                                                    } else {
                                                      notifier.retryNextPage();
                                                    }
                                                  },
                                                  icon: const Icon(
                                                      Icons.refresh_rounded),
                                                  label: const Text(
                                                      'Retry loading'),
                                                ),
                                              ),
                                            );
                                          }
                                          return Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Center(
                                              child: OutlinedButton.icon(
                                                onPressed: catalog.isLoading
                                                    ? null
                                                    : () => ref
                                                        .read(
                                                            apiExerciseCatalogProvider
                                                                .notifier)
                                                        .loadNextPage(),
                                                icon: const Icon(
                                                    Icons.expand_more_rounded),
                                                label: const Text(
                                                    'Load more exercises'),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
              ),
              const SizedBox(height: 12),
              if (_saveError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_saveError!, style: _body(11, color: _P.red)),
                ),
              _PaperButton(
                label: _saving
                    ? 'Saving…'
                    : '${widget.routine == null ? 'Save' : 'Update'} routine (${picked.length})',
                icon: Icons.check_rounded,
                onPressed: picked.isEmpty || _saving ? null : _saveRoutine,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;

  const _RoundBtn({required this.icon, required this.onTap, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return _Pressable(
      onTap: onTap,
      scale: 0.9,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _P.sheet,
          border: Border.all(
            color: enabled ? _P.ink.withValues(alpha: 0.65) : _P.rule,
            width: 1.1,
          ),
        ),
        child: Icon(
          icon,
          size: size * 0.5,
          color: enabled ? _P.ink : _P.inkSoft.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}

// ============================================================
// LIVE WORKOUT — THE STAGE
// ============================================================

class LiveWorkout extends ConsumerStatefulWidget {
  final Routine routine;

  const LiveWorkout({super.key, required this.routine});

  @override
  ConsumerState<LiveWorkout> createState() => _LiveState();
}

class _LiveState extends ConsumerState<LiveWorkout> {
  late final Map<String, List<SetLog>> logs;
  late final Map<String, String?> tips;

  final started = DateTime.now();
  final PageController _pages = PageController();

  /// Bumps whenever a set is toggled or edited. Only listeners rebuild.
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  final ValueNotifier<int> _page = ValueNotifier<int>(0);

  /// Rest seconds remaining. Only the rest dock listens to this.
  final ValueNotifier<int> _rest = ValueNotifier<int>(0);
  int _restTotal = 0;

  final Set<int> _warmed = <int>{};
  Timer? timer;
  bool finished = false;

  @override
  void initState() {
    super.initState();

    final history = ref.read(historyProvider);

    logs = {};
    tips = {};

    for (final planned in widget.routine.items) {
      final last = lastPerformance(history, planned.id);
      final startWeight =
          last != null && last.isNotEmpty ? last.last.weight : 0.0;

      logs[planned.id] = [
        for (var i = 0; i < planned.sets; i++)
          SetLog(startWeight, planned.reps),
      ];

      if (last == null || last.isEmpty) {
        tips[planned.id] = null;
      } else {
        final previous =
            last.map((s) => '${fmtKg(s.weight)}×${s.reps}').join(', ');
        final hitAll = last.length >= planned.sets &&
            last.every((s) => s.reps >= planned.reps);
        tips[planned.id] = hitAll
            ? 'Last: $previous — every target met. Consider +2.5 kg if form and recovery feel right.'
            : 'Last: $previous';
      }
    }

    _warm(0);
    _warm(1);
  }

  Future<void> _warm(int index) async {
    final items = widget.routine.items;
    if (index < 0 || index >= items.length || !_warmed.add(index)) return;

    try {
      await ref.read(liveApiExerciseProvider(items[index].id).future);
    } catch (error) {
      debugPrint('EVOLVE demo prefetch failed for ${items[index].id}: $error');
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    _pages.dispose();
    _tick.dispose();
    _page.dispose();
    _rest.dispose();
    super.dispose();
  }

  // ---------------- Rest timer ----------------

  void startRest([int seconds = 90]) {
    timer?.cancel();

    final extending = _rest.value > 0;
    _restTotal = extending ? math.max(_restTotal, seconds) : seconds;
    _rest.value = seconds > 0 ? seconds : 0;

    if (_rest.value == 0) return;

    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final v = _rest.value;
      if (v <= 1) {
        t.cancel();
        HapticFeedback.heavyImpact();
      }
      _rest.value = v > 0 ? v - 1 : 0;
    });
  }

  void skipRest() {
    timer?.cancel();
    _rest.value = 0;
  }

  // ---------------- Set events ----------------

  bool get _allDone => logs.values.every((sets) => sets.every((s) => s.done));

  void _onSetChanged(bool done) {
    _tick.value++;

    if (done) {
      if (_allDone) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.lightImpact();
      }
      startRest();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  void _onEdited() => _tick.value++;

  void _goTo(int index) {
    if (index < 0 || index >= widget.routine.items.length) return;
    HapticFeedback.selectionClick();
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  void _openApiExerciseDetail(ApiExercise exercise) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _P.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _LiveApiExerciseDetail(exercise: exercise),
    );
  }

  // ---------------- Finish ----------------

  Future<void> finish() async {
    if (finished) return;

    finished = true;
    timer?.cancel();

    final completed = <String, List<SetLog>>{};
    var doneSets = 0;
    var volume = 0.0;

    logs.forEach((id, sets) {
      final done = sets.where((s) => s.done).toList();
      if (done.isNotEmpty) {
        completed[id] = done;
        doneSets += done.length;
        for (final s in done) {
          volume += s.weight * s.reps;
        }
      }
    });

    final seconds = DateTime.now().difference(started).inSeconds;

    if (completed.isNotEmpty) {
      ref.read(historyProvider.notifier).add(
            Session(
              widget.routine.name,
              DateTime.now(),
              seconds,
              completed,
              exerciseNames: {
                for (final item in widget.routine.items)
                  if (item.exerciseName != null) item.id: item.exerciseName!,
              },
            ),
          );

      HapticFeedback.mediumImpact();

      await _showAnimatedDialog<void>(
        context,
        label: 'Session complete',
        dismissible: false,
        builder: (dialogContext) => _SummaryDialog(
          name: widget.routine.name,
          seconds: seconds,
          sets: doneSets,
          volume: volume,
          exercises: completed.length,
          onClose: () => Navigator.pop(dialogContext),
        ),
      );
    }

    if (!mounted) return;
    Navigator.pop(context);
  }

  // ---------------- Build ----------------

  @override
  Widget build(BuildContext context) {
    final items = widget.routine.items;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: _PaperBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            centerTitle: true,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            foregroundColor: _P.ink,
            iconTheme: const IconThemeData(color: _P.ink),
            title: Text(
              widget.routine.name.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _caps(12, color: _P.ink, spacing: 2.8),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  finish();
                },
                child: Text('FINISH',
                    style: _caps(11,
                        color: _P.red, spacing: 2, weight: FontWeight.w800)),
              ),
            ],
          ),
          bottomNavigationBar: _restDock(),
          body: Column(
            children: [
              _chapterBar(items.length),
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: items.length,
                  physics: const BouncingScrollPhysics(),
                  onPageChanged: (i) {
                    _page.value = i;
                    HapticFeedback.selectionClick();
                    _warm(i);
                    _warm(i + 1);
                  },
                  itemBuilder: (context, i) {
                    final planned = items[i];
                    return _ExercisePage(
                      key: ValueKey('page-${planned.id}-$i'),
                      planned: planned,
                      index: i,
                      total: items.length,
                      sets: logs[planned.id] ?? const [],
                      tip: tips[planned.id],
                      tick: _tick,
                      onSetChanged: _onSetChanged,
                      onEdited: _onEdited,
                      onOpenDetail: _openApiExerciseDetail,
                      onPrev: i > 0 ? () => _goTo(i - 1) : null,
                      onNext: i < items.length - 1 ? () => _goTo(i + 1) : null,
                      onFinish: () {
                        finish();
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chapterBar(int count) {
    return AnimatedBuilder(
      animation: Listenable.merge([_tick, _page]),
      builder: (context, _) {
        final items = widget.routine.items;
        var total = 0;
        var done = 0;
        for (final s in logs.values) {
          total += s.length;
          done += s.where((x) => x.done).length;
        }
        final allDone = total > 0 && done == total;

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Column(
            children: [
              Row(
                children: [
                  for (var i = 0; i < count; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _goTo(i),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 6)
                              .copyWith(right: i == count - 1 ? 0 : 5),
                          child: _segment(items[i].id, i == _page.value),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_roman(_page.value)}  /  ${_roman(count - 1)}',
                    style: _serif(15,
                        style: FontStyle.italic,
                        weight: FontWeight.w700,
                        color: _P.red,
                        spacing: 1),
                  ),
                  Text(
                    allDone ? 'SESSION COMPLETE' : '$done / $total SETS',
                    style: _caps(10,
                        color: allDone ? _P.green : _P.inkSoft, spacing: 1.8),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _segment(String id, bool active) {
    final sets = logs[id] ?? const <SetLog>[];
    final done = sets.where((s) => s.done).length;
    final factor = sets.isEmpty ? 0.0 : done / sets.length;
    final complete = sets.isNotEmpty && done == sets.length;

    return Container(
      height: active ? 6 : 4,
      decoration: BoxDecoration(
        color: active ? _P.rule : _P.rule.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(4),
        border: active
            ? Border.all(color: _P.ink.withValues(alpha: 0.25), width: 0.7)
            : null,
      ),
      alignment: Alignment.centerLeft,
      child: AnimatedFractionallySizedBox(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        widthFactor: factor,
        heightFactor: 1,
        child: Container(
          decoration: BoxDecoration(
            color: complete ? _P.green : _P.blue,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }

  // ---------------- Rest dock ----------------

  Widget _restDock() {
    return ValueListenableBuilder<int>(
      valueListenable: _rest,
      builder: (context, rest, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: rest <= 0
              ? const SizedBox(width: double.infinity)
              : _restBar(rest),
        );
      },
    );
  }

  Widget _restBar(int rest) {
    final urgent = rest <= 5;
    final progress =
        _restTotal == 0 ? 0.0 : (rest / _restTotal).clamp(0.0, 1.0).toDouble();

    return Container(
      decoration: BoxDecoration(
        color: _P.sheet,
        border: Border(
            top: BorderSide(color: _P.ink.withValues(alpha: 0.35), width: 1)),
        boxShadow: const [
          BoxShadow(color: _P.shadow, blurRadius: 14, offset: Offset(0, -4)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
          child: Row(
            children: [
              SizedBox(
                width: 62,
                height: 62,
                child: CustomPaint(
                  painter: _RestDialPainter(progress: progress, urgent: urgent),
                  child: Center(
                    child: Text(
                      '$rest',
                      style: _serif(
                        17,
                        weight: FontWeight.w700,
                        color: urgent ? _P.red : _P.ink,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('REST', style: _caps(9, color: _P.red, spacing: 2.6)),
                  const SizedBox(height: 2),
                  Text(
                    '${rest ~/ 60}:${(rest % 60).toString().padLeft(2, '0')}',
                    style: _serif(30,
                        weight: FontWeight.w700, spacing: 0.5, height: 1.1),
                  ),
                ],
              ),
              const Spacer(),
              TextButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  startRest(rest + 30);
                },
                child: Text('+30s',
                    style: _caps(12,
                        color: _P.blue, spacing: 0.8, weight: FontWeight.w800)),
              ),
              TextButton(
                onPressed: skipRest,
                child: Text('Skip',
                    style: _caps(12,
                        color: _P.inkSoft,
                        spacing: 0.8,
                        weight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RestDialPainter extends CustomPainter {
  final double progress;
  final bool urgent;

  const _RestDialPainter({required this.progress, required this.urgent});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;

    canvas.drawCircle(c, r - 1, Paint()..color = _P.paper);
    canvas.drawCircle(
      c,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = _P.ink.withValues(alpha: 0.8),
    );

    const ticks = 60;
    for (var i = 0; i < ticks; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / ticks;
      final lit = i / ticks < progress;
      final major = i % 5 == 0;

      final r1 = r - 4;
      final r2 = r1 - (major ? 7 : 4);

      canvas.drawLine(
        c + Offset(math.cos(a) * r1, math.sin(a) * r1),
        c + Offset(math.cos(a) * r2, math.sin(a) * r2),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = major ? 1.8 : 1.1
          ..color =
              lit ? (urgent ? _P.red : _P.blue) : _P.ink.withValues(alpha: 0.2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RestDialPainter old) =>
      old.progress != progress || old.urgent != urgent;
}

// ============================================================
// ONE EXERCISE PAGE
// ============================================================

class _ExercisePage extends ConsumerWidget {
  final PlannedEx planned;
  final int index;
  final int total;
  final List<SetLog> sets;
  final String? tip;
  final ValueNotifier<int> tick;
  final void Function(bool done) onSetChanged;
  final VoidCallback onEdited;
  final void Function(ApiExercise exercise) onOpenDetail;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback onFinish;

  const _ExercisePage({
    super.key,
    required this.planned,
    required this.index,
    required this.total,
    required this.sets,
    required this.tip,
    required this.tick,
    required this.onSetChanged,
    required this.onEdited,
    required this.onOpenDetail,
    required this.onPrev,
    required this.onNext,
    required this.onFinish,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exercise = exById[planned.id];
    final api = ref.watch(liveApiExerciseProvider(planned.id));
    final exerciseName = exercise?.name ?? planned.exerciseName ?? planned.id;
    final muscleName = exercise?.muscle ??
        (planned.targetMuscles.isEmpty ? '' : planned.targetMuscles.join(', '));
    final equipment = exercise?.equipment ?? planned.equipment ?? '';
    final isBarbell = equipment.toLowerCase().contains('barbell');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
      physics: const BouncingScrollPhysics(),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _outlineNum(_roman(index), 54, alpha: 0.75),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTag('EXERCISE'),
                    const SizedBox(height: 6),
                    Text(
                      exerciseName,
                      style: _serif(28, height: 1.08, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${muscleName.isEmpty ? '' : '$muscleName  ·  '}'
                      '${planned.sets} × ${planned.reps}',
                      style: _body(12, color: _P.inkSoft),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // ---------- Demonstration stage ----------
        RepaintBoundary(
          child: api.when(
            loading: () => const _StageFrame(child: _GifStatus(loading: true)),
            error: (_, __) => _StageFrame(
              child: _GifStatus(
                label: 'Demo unavailable',
                onRetry: () =>
                    ref.invalidate(liveApiExerciseProvider(planned.id)),
              ),
            ),
            data: (online) {
              if (online == null) {
                return const _StageFrame(
                  child: _GifStatus(label: 'No demonstration found'),
                );
              }
              return _StageFrame(
                onTap: () => onOpenDetail(online),
                caption: online.targetMuscles.isEmpty
                    ? null
                    : online.targetMuscles.map(_capitalize).join(', '),
                child: online.gifUrl.trim().isEmpty
                    ? const _GifStatus(label: 'No GIF available')
                    : ExerciseGifImage(
                        url: online.gifUrl,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.contain,
                        cacheWidth: 360,
                        loadingBuilder: (_) => const _GifStatus(loading: true),
                        errorBuilder: (_, retry) => _GifStatus(
                          label: 'GIF failed to load',
                          onRetry: retry,
                        ),
                      ),
              );
            },
          ),
        ),

        if (isBarbell) ...[
          const SizedBox(height: 14),
          _BarbellCard(sets: sets, tick: tick),
        ],

        if (tip != null) ...[
          const SizedBox(height: 14),
          Transform.rotate(
            angle: -0.006,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
              decoration: BoxDecoration(
                color: _P.yellow.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(4),
                boxShadow: const [
                  BoxShadow(
                      color: _P.shadow, blurRadius: 8, offset: Offset(0, 4)),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child:
                        Icon(Icons.history_rounded, color: _P.brown, size: 15),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tip!,
                      style: _serif(13,
                          style: FontStyle.italic, height: 1.45, color: _P.ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 26),

        Row(
          children: [
            Text('SETS', style: _caps(10, color: _P.red, spacing: 2.6)),
            const Spacer(),
            ValueListenableBuilder<int>(
              valueListenable: tick,
              builder: (_, __, ___) {
                final done = sets.where((s) => s.done).length;
                final complete = done == sets.length && sets.isNotEmpty;
                return Text(
                  '$done / ${sets.length}',
                  style: _serif(16,
                      weight: FontWeight.w700,
                      color: complete ? _P.green : _P.blue,
                      spacing: 1),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        const _DashedRule(),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
          child: Row(
            children: [
              const SizedBox(width: 26),
              Expanded(
                child: Center(
                  child: Text('KILOGRAMS',
                      style: _caps(8, spacing: 1.8, weight: FontWeight.w800)),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Center(
                  child: Text('REPS',
                      style: _caps(8, spacing: 1.8, weight: FontWeight.w800)),
                ),
              ),
              const SizedBox(width: 50),
            ],
          ),
        ),

        for (var i = 0; i < sets.length; i++)
          _SetRow(
            key: ValueKey('${planned.id}-set-$i'),
            number: i + 1,
            log: sets[i],
            onChanged: onSetChanged,
            onEdited: onEdited,
          ),

        const SizedBox(height: 28),

        Row(
          children: [
            if (onPrev != null)
              Expanded(
                child: _PaperButton(
                  label: 'Previous',
                  ghost: true,
                  icon: Icons.arrow_back_rounded,
                  onPressed: onPrev,
                ),
              ),
            if (onPrev != null) const SizedBox(width: 12),
            Expanded(
              child: onNext != null
                  ? _PaperButton(
                      label: 'Next',
                      icon: Icons.arrow_forward_rounded,
                      onPressed: onNext,
                    )
                  : _PaperButton(
                      label: 'Complete',
                      icon: Icons.check_rounded,
                      onPressed: onFinish,
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------
// Stage frame (demonstration) — a taped-in photograph
// ------------------------------------------------------------

class _StageFrame extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? caption;

  const _StageFrame({required this.child, this.onTap, this.caption});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 252,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _P.rule.withValues(alpha: 0.9)),
                boxShadow: const [
                  BoxShadow(
                      color: _P.shadow, blurRadius: 14, offset: Offset(0, 6)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    if (onTap != null)
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: Row(
                          children: [
                            if (caption != null)
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: _P.ink.withValues(alpha: 0.78),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    caption!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _body(10,
                                        color: _P.sheet,
                                        weight: FontWeight.w600),
                                  ),
                                ),
                              ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: _P.red,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text('TECHNIQUE',
                                  style: _caps(9,
                                      color: Colors.white,
                                      spacing: 1.8,
                                      weight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Positioned(top: -9, left: 0, right: 0, child: _CenterTape()),
          ],
        ),
      ),
    );
  }
}

class _CenterTape extends StatelessWidget {
  const _CenterTape();

  @override
  Widget build(BuildContext context) =>
      const Center(child: _Tape(angle: -0.03));
}

// ------------------------------------------------------------
// Barbell visualizer
// ------------------------------------------------------------

const List<double> _plateSizes = [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25];
const double _barWeight = 20.0;

/// Plates needed on each side for [weight] (olympic bar, greedy).
List<double> _platesFor(double weight) {
  var remaining = (weight - _barWeight) / 2;
  final out = <double>[];
  if (remaining <= 0) return out;

  for (final p in _plateSizes) {
    while (remaining + 1e-6 >= p && out.length < 10) {
      out.add(p);
      remaining -= p;
    }
  }
  return out;
}

String _plateLabel(double p) =>
    p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toString();

class _BarbellCard extends StatelessWidget {
  final List<SetLog> sets;
  final ValueNotifier<int> tick;

  const _BarbellCard({required this.sets, required this.tick});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: tick,
      builder: (context, _, __) {
        SetLog? working;
        for (final s in sets) {
          if (!s.done) {
            working = s;
            break;
          }
        }
        working ??= sets.isEmpty ? null : sets.last;

        final weight = working?.weight ?? 0.0;
        final plates = _platesFor(weight);

        String caption;
        if (weight <= 0) {
          caption = 'Enter a weight to see your plates';
        } else if (weight < _barWeight) {
          caption = 'Lighter than an olympic bar (${fmtKg(_barWeight)} kg)';
        } else if (plates.isEmpty) {
          caption = 'Empty bar — ${fmtKg(_barWeight)} kg';
        } else {
          caption = 'Per side:  ${plates.map(_plateLabel).join('  +  ')}';
        }

        return _Sheet(
          radius: 14,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('BARBELL', style: _caps(9, color: _P.red, spacing: 2.6)),
                  const Spacer(),
                  Text(
                    weight > 0 ? '${fmtKg(weight)} kg' : '— kg',
                    style: _serif(18, weight: FontWeight.w700, color: _P.blue),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 64,
                width: double.infinity,
                child: CustomPaint(
                  painter: _BarbellPainter(
                      plates: plates, loaded: weight >= _barWeight),
                ),
              ),
              const SizedBox(height: 10),
              const _DashedRule(alpha: 0.5),
              const SizedBox(height: 10),
              Text(
                caption,
                style: _serif(13,
                    style: FontStyle.italic, color: _P.inkSoft, height: 1.4),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BarbellPainter extends CustomPainter {
  final List<double> plates;
  final bool loaded;

  const _BarbellPainter({required this.plates, required this.loaded});

  static Color _colorFor(double kg) {
    if (kg >= 25) return _P.red;
    if (kg >= 20) return _P.blue;
    if (kg >= 15) return _P.amber;
    if (kg >= 10) return _P.green;
    if (kg >= 5) return _P.inkSoft;
    if (kg >= 2.5) return const Color(0xFF9C927E);
    return _P.rule;
  }

  static double _heightFor(double kg) => 22 + (kg / 25) * 36;

  static double _thicknessFor(double kg) {
    if (kg >= 10) return 9;
    if (kg >= 5) return 7;
    return 5;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final cx = size.width / 2;

    const steel = Color(0xFF8A8478);

    // Shaft
    canvas.drawLine(
      Offset(8, cy),
      Offset(size.width - 8, cy),
      Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = steel,
    );

    // Centre knurling (pencil ticks)
    for (var i = -5; i <= 5; i++) {
      canvas.drawLine(
        Offset(cx + i * 3.0, cy - 4),
        Offset(cx + i * 3.0, cy + 4),
        Paint()
          ..strokeWidth = 0.7
          ..color = _P.ink.withValues(alpha: 0.55),
      );
    }

    // Collars
    for (final dir in const [-1, 1]) {
      final x = cx + dir * 54.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, cy), width: 6, height: 26),
          const Radius.circular(2),
        ),
        Paint()..color = _P.ink.withValues(alpha: 0.75),
      );
    }

    if (!loaded) return;

    // Plates (mirrored on both sides)
    for (final dir in const [-1, 1]) {
      var offset = 54.0 + 5.0;

      for (final kg in plates) {
        final h = _heightFor(kg);
        final t = _thicknessFor(kg);
        final left = dir == 1 ? cx + offset : cx - offset - t;

        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(left, cy - h / 2, t, h),
          const Radius.circular(2.5),
        );

        canvas.drawRRect(rect, Paint()..color = _colorFor(kg));
        canvas.drawRRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = _P.ink.withValues(alpha: 0.55),
        );

        offset += t + 1.5;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarbellPainter old) =>
      old.plates.length != plates.length ||
      old.loaded != loaded ||
      !_sameList(old.plates, plates);

  static bool _sameList(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

// ------------------------------------------------------------
// Set row — owns its controllers
// ------------------------------------------------------------

class _SetRow extends StatefulWidget {
  final int number;
  final SetLog log;
  final void Function(bool done) onChanged;
  final VoidCallback onEdited;

  const _SetRow({
    super.key,
    required this.number,
    required this.log,
    required this.onChanged,
    required this.onEdited,
  });

  @override
  State<_SetRow> createState() => _SetRowState();
}

class _SetRowState extends State<_SetRow> {
  late final TextEditingController _weight = TextEditingController(
    text: widget.log.weight == 0 ? '' : fmtKg(widget.log.weight),
  );
  late final TextEditingController _reps =
      TextEditingController(text: '${widget.log.reps}');

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => widget.log.done = !widget.log.done);
    widget.onChanged(widget.log.done);
  }

  void _bumpWeight(double delta) {
    HapticFeedback.selectionClick();
    final next = math.max(0.0, widget.log.weight + delta);
    widget.log.weight = (next * 100).round() / 100;
    _weight.text = widget.log.weight == 0 ? '' : fmtKg(widget.log.weight);
    widget.onEdited();
  }

  void _bumpReps(int delta) {
    HapticFeedback.selectionClick();
    widget.log.reps = math.max(0, widget.log.reps + delta);
    _reps.text = '${widget.log.reps}';
    widget.onEdited();
  }

  Widget _field(TextEditingController controller,
      {required bool decimal, required ValueChanged<String> onChanged}) {
    return Container(
      decoration: BoxDecoration(
        border:
            Border(bottom: BorderSide(color: _P.ink.withValues(alpha: 0.4))),
      ),
      child: TextField(
        controller: controller,
        textAlign: TextAlign.center,
        cursorColor: _P.blue,
        keyboardType: decimal
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.number,
        inputFormatters: [
          decimal
              ? FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
              : FilteringTextInputFormatter.digitsOnly,
        ],
        style: _num(17),
        decoration: InputDecoration(
          hintText: '0',
          hintStyle: _num(17, color: _P.inkSoft.withValues(alpha: 0.4)),
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.log.done;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.only(top: 9),
      padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
      decoration: BoxDecoration(
        color: done
            ? Color.alphaBlend(_P.green.withValues(alpha: 0.1), _P.sheet)
            : _P.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: done ? _P.green.withValues(alpha: 0.55) : _P.rule,
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x143B2F1A), blurRadius: 6, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              _two(widget.number),
              style: _serif(14,
                  color: done ? _P.green : _P.red,
                  style: FontStyle.italic,
                  weight: FontWeight.w700,
                  spacing: 0.3),
            ),
          ),
          _RoundBtn(
            icon: Icons.remove_rounded,
            size: 26,
            onTap: () => _bumpWeight(-2.5),
          ),
          Expanded(
            child: _field(
              _weight,
              decimal: true,
              onChanged: (v) {
                widget.log.weight = double.tryParse(v) ?? 0;
                widget.onEdited();
              },
            ),
          ),
          _RoundBtn(
            icon: Icons.add_rounded,
            size: 26,
            onTap: () => _bumpWeight(2.5),
          ),
          const SizedBox(width: 8),
          _RoundBtn(
            icon: Icons.remove_rounded,
            size: 26,
            onTap: () => _bumpReps(-1),
          ),
          Expanded(
            child: _field(
              _reps,
              decimal: false,
              onChanged: (v) {
                widget.log.reps = int.tryParse(v) ?? 0;
                widget.onEdited();
              },
            ),
          ),
          _RoundBtn(
            icon: Icons.add_rounded,
            size: 26,
            onTap: () => _bumpReps(1),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: done ? 'Mark set incomplete' : 'Complete set',
            child: GestureDetector(
              onTap: _toggle,
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? _P.green : Colors.transparent,
                  border: done
                      ? null
                      : Border.all(
                          color: _P.inkSoft.withValues(alpha: 0.6), width: 1.2),
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 22,
                  color:
                      done ? Colors.white : _P.inkSoft.withValues(alpha: 0.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// SUMMARY DIALOG
// ============================================================

class _SummaryDialog extends StatelessWidget {
  final String name;
  final int seconds;
  final int sets;
  final double volume;
  final int exercises;
  final VoidCallback onClose;

  const _SummaryDialog({
    required this.name,
    required this.seconds,
    required this.sets,
    required this.volume,
    required this.exercises,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Material(
          color: Colors.transparent,
          child: _Sheet(
            ruled: true,
            tape: true,
            radius: 10,
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.rotate(
                  angle: -0.14,
                  child: SizedBox(
                    width: 72,
                    height: 72,
                    child: CustomPaint(
                      painter: const _StampRingPainter(),
                      child: const Center(
                        child:
                            Icon(Icons.check_rounded, color: _P.red, size: 34),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Session complete',
                  textAlign: TextAlign.center,
                  style: _serif(32, height: 1.1, weight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  name.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: _caps(10, color: _P.red, spacing: 3),
                ),
                const SizedBox(height: 22),
                const _DashedRule(),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryStat(
                        label: 'time',
                        child: Text(
                          fmtMin(seconds),
                          style: _serif(26, weight: FontWeight.w700, height: 1),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: 'sets',
                        child: _CountUp(
                          value: sets.toDouble(),
                          style: _serif(26, weight: FontWeight.w700, height: 1),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: 'kg volume',
                        child: _CountUp(
                          value: volume,
                          format: (v) => fmtKg(v),
                          style: _serif(26, weight: FontWeight.w700, height: 1),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '$exercises ${exercises == 1 ? 'exercise' : 'exercises'} logged',
                  style: _body(11, color: _P.inkSoft),
                ),
                const SizedBox(height: 26),
                _PaperButton(
                  label: 'Return',
                  icon: Icons.arrow_forward_rounded,
                  onPressed: onClose,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StampRingPainter extends CustomPainter {
  const _StampRingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;
    final red = _P.red.withValues(alpha: 0.85);

    canvas.drawCircle(
      c,
      r - 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = red,
    );
    canvas.drawCircle(
      c,
      r - 7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = red,
    );

    final dot = Paint()..color = red;
    for (var i = 0; i < 36; i++) {
      final a = i * 2 * math.pi / 36;
      canvas.drawCircle(
        c + Offset(math.cos(a) * (r - 11), math.sin(a) * (r - 11)),
        0.9,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StampRingPainter old) => false;
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final Widget child;

  const _SummaryStat({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        const SizedBox(height: 8),
        Text(label.toUpperCase(), style: _caps(8, spacing: 1.8)),
      ],
    );
  }
}

// ============================================================
// STATUS + DETAIL WIDGETS
// ============================================================

class _GifStatus extends StatelessWidget {
  final bool loading;
  final String label;
  final VoidCallback? onRetry;

  const _GifStatus({
    this.loading = false,
    this.label = 'Loading...',
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: _P.paper,
      alignment: Alignment.center,
      child: loading
          ? const SizedBox(
              width: 22,
              height: 22,
              child:
                  CircularProgressIndicator(strokeWidth: 1.8, color: _P.blue),
            )
          : InkWell(
              onTap: onRetry,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.image_not_supported_outlined,
                        color: _P.inkSoft, size: 22),
                    const SizedBox(height: 6),
                    Text(
                      onRetry == null ? label : '$label · Tap to retry',
                      textAlign: TextAlign.center,
                      style: _body(11, color: _P.inkSoft),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _LiveApiExerciseDetail extends StatelessWidget {
  final ApiExercise exercise;

  const _LiveApiExerciseDetail({required this.exercise});

  @override
  Widget build(BuildContext context) {
    Widget section(String title, List<String> values) {
      if (values.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(),
                style: _caps(10, color: _P.red, spacing: 2.4)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final value in values)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border:
                          Border.all(color: _P.blue.withValues(alpha: 0.55)),
                    ),
                    child: Text(_capitalize(value),
                        style: _body(11, color: _P.blue)),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return DefaultTextStyle.merge(
      style: const TextStyle(color: _P.ink),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            22,
            14,
            22,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Handle(),
              const SizedBox(height: 20),
              const _SectionTag('TECHNIQUE'),
              const SizedBox(height: 6),
              Text(
                exercise.name,
                style: _serif(30, height: 1.1, weight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const _Scribble(),
              const SizedBox(height: 16),
              RepaintBoundary(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _P.rule),
                    boxShadow: const [
                      BoxShadow(
                          color: _P.shadow,
                          blurRadius: 12,
                          offset: Offset(0, 5)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: AspectRatio(
                      aspectRatio: 1.1,
                      child: exercise.gifUrl.trim().isEmpty
                          ? const _GifStatus(label: 'No GIF available')
                          : ExerciseGifImage(
                              url: exercise.gifUrl,
                              width: double.infinity,
                              height: double.infinity,
                              fit: BoxFit.contain,
                              cacheWidth: 480,
                              loadingBuilder: (_) =>
                                  const _GifStatus(loading: true),
                              errorBuilder: (_, retry) => _GifStatus(
                                label: 'GIF failed to load',
                                onRetry: retry,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              section('Primary muscles', exercise.targetMuscles),
              section('Secondary muscles', exercise.secondaryMuscles),
              section('Body parts', exercise.bodyParts),
              section('Equipment', exercise.equipments),
              if (exercise.instructions.isNotEmpty) ...[
                Text('METHOD', style: _caps(10, color: _P.red, spacing: 2.4)),
                const SizedBox(height: 14),
                for (var i = 0; i < exercise.instructions.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 36,
                          child: Text(
                            _roman(i),
                            style: _serif(15,
                                color: _P.red,
                                style: FontStyle.italic,
                                weight: FontWeight.w700,
                                spacing: 0.4),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            exercise.instructions[i].replaceFirst(
                              RegExp(r'^Step\s*\d+\s*:\s*',
                                  caseSensitive: false),
                              '',
                            ),
                            style: _body(13, height: 1.55),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              Text(
                'Use a manageable weight and prioritize controlled technique. Stop if you feel pain.',
                style: _serif(12,
                    style: FontStyle.italic, color: _P.inkSoft, height: 1.5),
              ),
              const SizedBox(height: 22),
              _PaperButton(
                label: 'Done',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
