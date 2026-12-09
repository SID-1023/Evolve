import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data.dart';
import 'workouts.dart';

// ============================================================
// EVOLVE — HOME  ·  "FIELD NOTES"  (paper edition)
//
// Same sections, same data logic as "The Chronograph" — only the
// visual layer changed: warm paper, ink, tape, stamps, pencil shading.
//
// This file is self-contained for styling. It no longer needs
// core/atelier.dart or core/theme.dart. It still needs:
//   core/data.dart  → profileProvider, historyProvider, routinesProvider,
//                     weightsProvider, Routine, exById, streak(),
//                     bestOneRms(), fmtKg(), fmtMin()
//   workouts.dart   → LiveWorkout
//
// Tip: for a more handwritten feel, swap _serif() to a Google Font
// (e.g. Fraunces / Newsreader) — one function, one place.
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

const _romans = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];
String _roman(int i) => i < _romans.length ? _romans[i] : '${i + 1}';
String _two(int n) => n.toString().padLeft(2, '0');

// ============================================================
// SCREEN
// ============================================================

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeState();
}

class _HomeState extends ConsumerState<HomeScreen> {
  /// Routine chosen by the user. Null = automatic rotation.
  String? _pickedRoutineId;

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const _weekdaysShort = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun'
  ];

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  int _key(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  String _dayLabel(DateTime date, DateTime now) {
    if (_sameDay(date, now)) return 'Today';
    if (_sameDay(date, DateTime(now.year, now.month, now.day - 1))) {
      return 'Yesterday';
    }
    return '${_weekdaysShort[date.weekday - 1]} ${date.day} ${_months[date.month - 1]}';
  }

  Future<void> _startWorkout(Routine routine) async {
    HapticFeedback.mediumImpact();

    await Navigator.push<void>(
      context,
      PageRouteBuilder<void>(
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
      ),
    );
  }

  String _coachNote({
    required bool hasHistory,
    required int remaining,
    required int streakDays,
    required int weeklyGoal,
  }) {
    if (!hasHistory) {
      return 'The first session is the hardest one. Begin when you are ready.';
    }
    if (remaining <= 0) {
      return 'Weekly goal reached. Recover well — progress is built in rest.';
    }
    if (streakDays >= 7) {
      return '$streakDays days in a row. Protect the streak, not the ego.';
    }
    if (remaining == weeklyGoal) {
      return 'A fresh week. One session is all it takes to set the tone.';
    }
    return 'Consistency over intensity. $remaining to go this week.';
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final history = ref.watch(historyProvider);
    final routines = ref.watch(routinesProvider);
    final weights = ref.watch(weightsProvider);

    final now = DateTime.now();

    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 18
            ? 'Good afternoon'
            : 'Good evening';

    // ---------------- Month numbers ----------------
    final monthlySessions = history.where((s) {
      return s.date.year == now.year && s.date.month == now.month;
    }).toList();

    final monthlyMinutes =
        monthlySessions.fold<int>(0, (total, s) => total + s.seconds) ~/ 60;

    // ---------------- Week numbers ----------------
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final weekDays = [
      for (var i = 0; i < 7; i++)
        DateTime(monday.year, monday.month, monday.day + i),
    ];

    var doneMask = 0;
    var futureMask = 0;
    for (var i = 0; i < 7; i++) {
      final day = weekDays[i];
      final done =
          history.any((s) => _sameDay(s.date, day) && s.hasCompletedWork);
      if (done) doneMask |= 1 << i;
      if (day.isAfter(now) && !_sameDay(day, now)) futureMask |= 1 << i;
    }
    final todayIndex = now.weekday - 1;

    final weeklySessions = history.where((s) {
      return !s.date.isBefore(monday) &&
          s.date
              .isBefore(DateTime(monday.year, monday.month, monday.day + 7)) &&
          s.hasCompletedWork;
    }).length;

    final weeklyGoal = math.max(1, math.min(7, profile.days));
    final weeklyProgress =
        (weeklySessions / weeklyGoal).clamp(0.0, 1.0).toDouble();
    final remaining = weeklyGoal - weeklySessions;

    final goalMessage = remaining <= 0
        ? 'Goal reached. Outstanding.'
        : remaining == 1
            ? 'One more session to reach your goal'
            : '$remaining more sessions to reach your goal';

    final currentStreak = streak(history).toInt();

    // ---------------- Per-day aggregates ----------------
    final counts = <int, int>{};
    final volumes = <int, double>{};
    for (final s in history) {
      if (!s.hasCompletedWork) continue;
      final k = _key(s.date);
      counts[k] = (counts[k] ?? 0) + 1;
      volumes[k] = (volumes[k] ?? 0) + s.volume;
    }

    // Last 7 rolling days (volume bars).
    final barDays = [
      for (var i = 0; i < 7; i++)
        DateTime(now.year, now.month, now.day - (6 - i)),
    ];
    final barValues = [for (final d in barDays) volumes[_key(d)] ?? 0.0];
    final barLabels = [
      for (final d in barDays) _weekdaysShort[d.weekday - 1][0]
    ];

    // Five-week heat map ending this week.
    final heatStart = DateTime(monday.year, monday.month, monday.day - 28);
    final heatVolumes = <double>[];
    final heatCounts = <int>[];
    for (var i = 0; i < 35; i++) {
      final d = DateTime(heatStart.year, heatStart.month, heatStart.day + i);
      heatCounts.add(counts[_key(d)] ?? 0);
      heatVolumes.add(volumes[_key(d)] ?? 0.0);
    }
    final maxHeatVolume = heatVolumes.fold<double>(0, math.max);
    final heat = [
      for (var i = 0; i < 35; i++)
        heatCounts[i] == 0
            ? 0.0
            : (maxHeatVolume <= 0
                ? 0.6
                : 0.35 + 0.65 * (heatVolumes[i] / maxHeatVolume)),
    ];
    final heatToday = 28 + todayIndex;

    // ---------------- Targets for gauges ----------------
    const milestones = [3, 7, 14, 30, 60, 100, 200];
    final streakTarget = milestones.firstWhere(
      (m) => m > currentStreak,
      orElse: () => currentStreak + 1,
    );
    final sessionTarget = math.max(1, weeklyGoal * 4);
    final minuteTarget = math.max(60, weeklyGoal * 4 * 45);

    // ---------------- Records / weight ----------------
    final personalRecords = bestOneRms(history).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final currentWeight = weights.isEmpty ? null : weights.last;
    final weightTrend =
        weights.length > 10 ? weights.sublist(weights.length - 10) : weights;
    final weightDelta =
        weights.length > 1 ? weights.last - weights[weights.length - 2] : null;

    // ---------------- Which routine is "today"? ----------------
    Routine? selected;
    if (routines.isNotEmpty) {
      for (final routine in routines) {
        if (routine.id == _pickedRoutineId) selected = routine;
      }
      selected ??= routines[history.length % routines.length];
    }

    // ---------------- Staggered entrance (first sections only) ----------------
    var order = 0;
    Widget reveal(Widget child) {
      final step = order;
      order++;
      return RepaintBoundary(
        child: _Reveal(
          animate: step < 6,
          delay: Duration(milliseconds: 80 * step),
          child: child,
        ),
      );
    }

    final ledgerCount = math.min(6, history.length);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: DefaultTextStyle.merge(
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
              // Static paper grain.
              const Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _GrainPainter()),
                  ),
                ),
              ),

              ListView(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 48),
                physics: const BouncingScrollPhysics(),
                children: [
                  // ====================================================
                  // 1. HEADER
                  // ====================================================
                  reveal(
                    _HomeHeader(
                      greeting: greeting,
                      weekday: _weekdays[now.weekday - 1],
                      dateLabel: '${now.day} ${_months[now.month - 1]}',
                      name: profile.name.isEmpty ? 'Athlete' : profile.name,
                      mode: profile.trainingMode,
                    ),
                  ),

                  const SizedBox(height: 30),

                  // ====================================================
                  // 2. TODAY'S SESSION
                  // ====================================================
                  if (selected != null) ...[
                    reveal(
                      _HeroSheet(
                        routine: selected,
                        weekday: _weekdays[now.weekday - 1],
                        onStart: () => _startWorkout(selected!),
                      ),
                    ),
                    if (routines.length > 1) ...[
                      const SizedBox(height: 12),
                      reveal(
                        _RoutineTabs(
                          routines: routines,
                          selectedId: selected.id,
                          onSelect: (id) {
                            if (id == selected!.id) return;
                            HapticFeedback.selectionClick();
                            setState(() => _pickedRoutineId = id);
                          },
                        ),
                      ),
                    ],
                  ] else
                    reveal(const _EmptyHero()),

                  const SizedBox(height: 22),

                  reveal(
                    _CoachNote(
                      text: _coachNote(
                        hasHistory: history.isNotEmpty,
                        remaining: remaining,
                        streakDays: currentStreak,
                        weeklyGoal: weeklyGoal,
                      ),
                    ),
                  ),

                  const SizedBox(height: 44),

                  // ====================================================
                  // 3. THIS WEEK
                  // ====================================================
                  const _SectionHeader('This week', eyebrow: 'THE DIAL'),

                  RepaintBoundary(
                    child: _WeekSheet(
                      progress: weeklyProgress,
                      sessions: weeklySessions,
                      goal: weeklyGoal,
                      doneMask: doneMask,
                      futureMask: futureMask,
                      todayIndex: todayIndex,
                      message: goalMessage,
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ====================================================
                  // 4. GAUGES
                  // ====================================================
                  RepaintBoundary(
                    child: Row(
                      children: [
                        Expanded(
                          child: _Gauge(
                            value: currentStreak.toDouble(),
                            target: streakTarget.toDouble(),
                            label: 'Streak',
                            sub: 'next: $streakTarget',
                            icon: Icons.local_fire_department_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Gauge(
                            value: monthlySessions.length.toDouble(),
                            target: sessionTarget.toDouble(),
                            label: 'Sessions',
                            sub: 'goal: $sessionTarget',
                            icon: Icons.calendar_month_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Gauge(
                            value: monthlyMinutes.toDouble(),
                            target: minuteTarget.toDouble(),
                            label: 'Minutes',
                            sub: 'goal: $minuteTarget',
                            icon: Icons.timer_outlined,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 44),

                  // ====================================================
                  // 5. INSIGHTS
                  // ====================================================
                  const _SectionHeader('Insights', eyebrow: 'VOLUME & RHYTHM'),

                  RepaintBoundary(
                    child: _InsightsSheet(
                      barValues: barValues,
                      barLabels: barLabels,
                      heat: heat,
                      heatToday: heatToday,
                    ),
                  ),

                  const SizedBox(height: 44),

                  // ====================================================
                  // 6. BODY & GOAL
                  // ====================================================
                  const _SectionHeader('Body & goal', eyebrow: 'RIGHT NOW'),

                  RepaintBoundary(
                    child: _BodySheet(
                      trend: weightTrend,
                      current: currentWeight,
                      delta: weightDelta,
                      goal: profile.goal,
                    ),
                  ),

                  // ====================================================
                  // 7. PERSONAL RECORDS
                  // ====================================================
                  if (personalRecords.isNotEmpty) ...[
                    const SizedBox(height: 44),
                    const _SectionHeader('Personal bests',
                        eyebrow: 'ESTIMATED 1RM'),
                    _RecordDeck(
                      records: [
                        for (final r in personalRecords.take(5))
                          _RecordData(
                            exerciseNameForId(
                              r.key,
                              routines: routines,
                              history: history,
                            ),
                            r.value,
                          ),
                      ],
                    ),
                  ],

                  // ====================================================
                  // 8. LEDGER
                  // ====================================================
                  const SizedBox(height: 44),
                  const _SectionHeader('The ledger',
                      eyebrow: 'RECENT SESSIONS'),

                  if (history.isEmpty)
                    _Sheet(
                      ruled: true,
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                      child: Column(
                        children: [
                          const Icon(Icons.edit_note_rounded,
                              color: _P.blue, size: 34),
                          const SizedBox(height: 12),
                          Text('Your ledger is empty', style: _serif(22)),
                          const SizedBox(height: 6),
                          Text(
                            'Finish your first session and it will be written here.',
                            textAlign: TextAlign.center,
                            style: _caps(12,
                                color: _P.inkSoft,
                                spacing: 0,
                                weight: FontWeight.w500),
                          ),
                        ],
                      ),
                    )
                  else
                    RepaintBoundary(
                      child: _Ledger(
                        entries: [
                          for (var i = 0; i < ledgerCount; i++)
                            _LedgerEntry(
                              name: history[i].name,
                              meta:
                                  '${_dayLabel(history[i].date, now)}  ·  ${fmtMin(history[i].seconds)}  ·  ${history[i].completedSets} sets',
                              volume: fmtKg(history[i].volume),
                            ),
                        ],
                      ),
                    ),

                  const SizedBox(height: 44),

                  const _Footer(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// SHARED PAPER PIECES
// ============================================================

/// A sheet of paper: soft drop shadow + a stacked-page edge,
/// optional ruled lines and optional strips of tape on top.
class _Sheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool ruled;
  final bool tape;
  final Color color;
  final Color? borderColor;

  const _Sheet({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 14,
    this.ruled = false,
    this.tape = false,
    this.color = _P.sheet,
    this.borderColor,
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

    if (!tape) return card;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        card,
        Positioned(top: -9, left: 26, child: _Tape(angle: -0.08)),
        Positioned(top: -9, right: 26, child: _Tape(angle: 0.06)),
      ],
    );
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

class _Reveal extends StatefulWidget {
  final Widget child;
  final bool animate;
  final Duration delay;

  const _Reveal({
    required this.child,
    required this.animate,
    required this.delay,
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

class _CountUp extends StatelessWidget {
  final double value;
  final TextStyle style;

  const _CountUp({required this.value, required this.style});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(v.round().toString(), style: style),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String eyebrow;

  const _SectionHeader(this.title, {required this.eyebrow});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(eyebrow, style: _caps(10, color: _P.red, spacing: 2.8)),
          const SizedBox(height: 4),
          Text(title, style: _serif(30, weight: FontWeight.w600)),
          const SizedBox(height: 4),
          const SizedBox(
            width: 90,
            height: 8,
            child: CustomPaint(painter: _ScribblePainter()),
          ),
        ],
      ),
    );
  }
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

// ============================================================
// 1. HEADER
// ============================================================

class _HomeHeader extends StatelessWidget {
  final String greeting;
  final String weekday;
  final String dateLabel;
  final String name;
  final String mode;

  const _HomeHeader({
    required this.greeting,
    required this.weekday,
    required this.dateLabel,
    required this.name,
    required this.mode,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${greeting.toUpperCase()}  ·  ${weekday.toUpperCase()} $dateLabel'
                    .toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _caps(10, color: _P.red, spacing: 2.4),
              ),
              const SizedBox(height: 10),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _serif(46, height: 1.0, weight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: _P.blue, size: 15),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      mode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _caps(12,
                          color: _P.inkSoft,
                          spacing: 0.2,
                          weight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _StampMonogram(letter: name.isEmpty ? 'E' : name[0].toUpperCase()),
      ],
    );
  }
}

class _StampMonogram extends StatelessWidget {
  final String letter;

  const _StampMonogram({required this.letter});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.14,
      child: SizedBox(
        width: 64,
        height: 64,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: const _StampRingPainter(),
            child: Center(
              child: Text(
                letter,
                style: _serif(28,
                    style: FontStyle.italic,
                    weight: FontWeight.w700,
                    color: _P.red,
                    height: 1),
              ),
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

// ============================================================
// 2. HERO SHEET
// ============================================================

class _HeroSheet extends StatelessWidget {
  final Routine routine;
  final String weekday;
  final Future<void> Function() onStart;

  const _HeroSheet({
    required this.routine,
    required this.weekday,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    final names = routine.items.map(exerciseNameForPlanned).toList();
    final shown = names.take(3).toList();
    final extra = names.length - shown.length;
    final minutes = (routine.totalSets * 2.5).round() + 5;

    final muscles = <String>[];
    for (final item in routine.items) {
      final m = exerciseMuscleForPlanned(item);
      if (m.isNotEmpty && !muscles.contains(m)) muscles.add(m);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _Sheet(
        ruled: true,
        tape: true,
        radius: 10,
        padding: const EdgeInsets.fromLTRB(24, 28, 22, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text("TODAY'S SESSION",
                    style: _caps(10, color: _P.red, spacing: 3)),
                const SizedBox(width: 12),
                const Expanded(child: _DashedRule()),
                const SizedBox(width: 12),
                Text(weekday.toUpperCase(), style: _caps(9, spacing: 2)),
              ],
            ),
            const SizedBox(height: 22),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topLeft,
                fit: StackFit.passthrough,
                children: [...previous, if (current != null) current],
              ),
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: Column(
                key: ValueKey(routine.id),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    routine.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _serif(38, height: 1.04, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  if (muscles.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < math.min(4, muscles.length); i++)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: _P.blue.withValues(alpha: 0.55)),
                            ),
                            child: Text(
                              muscles[i].toUpperCase(),
                              style: _caps(9, color: _P.blue, spacing: 1.6),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 18),
                  for (var i = 0; i < shown.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 30,
                            child: Text(
                              _roman(i),
                              style: _serif(14,
                                  color: _P.red,
                                  style: FontStyle.italic,
                                  weight: FontWeight.w700),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              shown[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _P.ink,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (extra > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 30),
                      child: Text(
                        '+ $extra more',
                        style: _caps(12, spacing: 0, weight: FontWeight.w500),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const _DashedRule(),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: _Stat(
                            value: '${routine.items.length}',
                            label: 'exercises'),
                      ),
                      Expanded(
                        child:
                            _Stat(value: '${routine.totalSets}', label: 'sets'),
                      ),
                      Expanded(
                        child: _Stat(value: '~$minutes', label: 'minutes'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _HoldStamp(onCompleted: onStart, size: 92),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;

  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: _serif(28, weight: FontWeight.w700, height: 1)),
        const SizedBox(height: 4),
        Text(label.toUpperCase(), style: _caps(8, spacing: 1.6)),
      ],
    );
  }
}

/// Press and hold to "stamp" the session open. A tap alone does nothing,
/// which prevents accidental starts. Screen readers get a direct tap action.
class _HoldStamp extends StatefulWidget {
  final Future<void> Function() onCompleted;
  final double size;

  const _HoldStamp({required this.onCompleted, this.size = 92});

  @override
  State<_HoldStamp> createState() => _HoldStampState();
}

class _HoldStampState extends State<_HoldStamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed) _done();
      });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    if (_busy) return;
    _busy = true;
    HapticFeedback.heavyImpact();
    await widget.onCompleted();
    if (!mounted) return;
    _busy = false;
    _c.value = 0;
  }

  void _down() {
    if (_busy) return;
    HapticFeedback.selectionClick();
    _c.forward();
  }

  void _up() {
    if (_busy) return;
    if (_c.status != AnimationStatus.completed) _c.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Hold to begin workout',
      onTap: _done,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _down(),
        onTapUp: (_) => _up(),
        onTapCancel: _up,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            return Transform.scale(
              scale: 1 - 0.05 * t,
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: CustomPaint(
                  painter: _HoldPainter(t),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.play_arrow_rounded,
                            color: Colors.white, size: 26),
                        Text(
                          'HOLD',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HoldPainter extends CustomPainter {
  final double t;

  const _HoldPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;

    canvas.drawCircle(
      c,
      r - 3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = _P.rule,
    );

    if (t > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - 3),
        -math.pi / 2,
        2 * math.pi * t,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = _P.ink,
      );
    }

    canvas.drawCircle(c, r - 11, Paint()..color = _P.red);

    final tick = Paint()
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.55);
    for (var i = 0; i < 40; i++) {
      final a = i * 2 * math.pi / 40;
      canvas.drawLine(
        c + Offset(math.cos(a) * (r - 15), math.sin(a) * (r - 15)),
        c + Offset(math.cos(a) * (r - 18), math.sin(a) * (r - 18)),
        tick,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HoldPainter old) => old.t != t;
}

class _RoutineTabs extends StatelessWidget {
  final List<Routine> routines;
  final String selectedId;
  final ValueChanged<String> onSelect;

  const _RoutineTabs({
    required this.routines,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: routines.length,
        itemBuilder: (context, index) {
          final routine = routines[index];
          final selected = routine.id == selectedId;

          return Semantics(
            button: true,
            selected: selected,
            label: 'Choose routine ${routine.name}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(routine.id),
              child: Padding(
                padding: const EdgeInsets.only(right: 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 220),
                      style: _caps(
                        11,
                        color: selected ? _P.ink : _P.inkSoft,
                        spacing: 2,
                      ),
                      child: Text(routine.name.toUpperCase()),
                    ),
                    const SizedBox(height: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      height: 3,
                      width: selected ? 28 : 0,
                      decoration: BoxDecoration(
                        color: _P.red,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero();

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      ruled: true,
      tape: true,
      radius: 10,
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 24),
      child: Center(
        child: Column(
          children: [
            const Icon(Icons.add_circle_outline_rounded,
                color: _P.blue, size: 32),
            const SizedBox(height: 14),
            Text('No session composed', style: _serif(22)),
            const SizedBox(height: 8),
            Text(
              'Compose a routine in the Workouts tab to see your session for today.',
              textAlign: TextAlign.center,
              style: _caps(12,
                  spacing: 0, weight: FontWeight.w500, color: _P.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}

/// Coach note as a yellow sticky note, slightly crooked.
class _CoachNote extends StatelessWidget {
  final String text;

  const _CoachNote({required this.text});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.012,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(
          color: _P.yellow,
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [
            BoxShadow(color: _P.shadow, blurRadius: 10, offset: Offset(0, 5)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("COACH'S NOTE",
                style: _caps(9, color: _P.brown, spacing: 2.6)),
            const SizedBox(height: 8),
            Text(
              text,
              style: _serif(16,
                  style: FontStyle.italic, height: 1.4, color: _P.ink),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// 3. THIS WEEK — DIAL
// ============================================================

class _WeekSheet extends StatelessWidget {
  final double progress;
  final int sessions;
  final int goal;
  final int doneMask;
  final int futureMask;
  final int todayIndex;
  final String message;

  const _WeekSheet({
    required this.progress,
    required this.sessions,
    required this.goal,
    required this.doneMask,
    required this.futureMask,
    required this.todayIndex,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
      child: Column(
        children: [
          Center(
            child: SizedBox(
              width: 264,
              height: 264,
              child: Semantics(
                label: '$sessions of $goal weekly sessions completed',
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: progress),
                  duration: const Duration(milliseconds: 1100),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => CustomPaint(
                    painter: _DialPainter(
                      progress: value,
                      doneMask: doneMask,
                      futureMask: futureMask,
                      todayIndex: todayIndex,
                    ),
                    child: child,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('THIS WEEK', style: _caps(8, spacing: 2.4)),
                        const SizedBox(height: 4),
                        Text('$sessions/$goal',
                            style: _serif(38,
                                weight: FontWeight.w700, height: 1.05)),
                        const SizedBox(height: 2),
                        Text('SESSIONS',
                            style: _caps(8, color: _P.red, spacing: 2.4)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const _DashedRule(),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: _serif(17, style: FontStyle.italic, height: 1.3),
          ),
        ],
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  final double progress;
  final int doneMask;
  final int futureMask;
  final int todayIndex;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  const _DialPainter({
    required this.progress,
    required this.doneMask,
    required this.futureMask,
    required this.todayIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;

    // Paper face
    canvas.drawCircle(c, r - 4, Paint()..color = _P.paper);

    // Double printed ring
    canvas.drawCircle(
      c,
      r - 3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = _P.ink,
    );
    canvas.drawCircle(
      c,
      r - 9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = _P.ink.withValues(alpha: 0.55),
    );

    // 60 ticks
    for (var i = 0; i < 60; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / 60;
      final major = i % 5 == 0;
      final r1 = r - 14;
      final r2 = r1 - (major ? 10 : 5);
      canvas.drawLine(
        c + Offset(math.cos(a) * r1, math.sin(a) * r1),
        c + Offset(math.cos(a) * r2, math.sin(a) * r2),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = major ? 1.8 : 0.9
          ..color = _P.ink.withValues(alpha: major ? 0.8 : 0.35),
      );
    }

    // Goal arc (pen stroke)
    final arcRect = Rect.fromCircle(center: c, radius: r - 36);
    canvas.drawArc(
      arcRect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = _P.rule.withValues(alpha: 0.8),
    );

    if (progress > 0) {
      canvas.drawArc(
        arcRect,
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = _P.blue,
      );

      final end = -math.pi / 2 + 2 * math.pi * progress;
      final knob =
          c + Offset(math.cos(end) * (r - 36), math.sin(end) * (r - 36));
      canvas.drawCircle(knob, 5.5, Paint()..color = _P.paper);
      canvas.drawCircle(knob, 3.4, Paint()..color = _P.blue);
    }

    // Seven day stamps
    final jewelRadius = r - 64;
    for (var i = 0; i < 7; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / 7;
      final p =
          c + Offset(math.cos(a) * jewelRadius, math.sin(a) * jewelRadius);

      final done = (doneMask >> i) & 1 == 1;
      final future = (futureMask >> i) & 1 == 1;
      final today = i == todayIndex;

      const jr = 11.0;

      if (done) {
        canvas.drawCircle(p, jr, Paint()..color = _P.red);
        canvas.drawCircle(
          p,
          jr - 3,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = Colors.white.withValues(alpha: 0.6),
        );
      } else {
        canvas.drawCircle(p, jr, Paint()..color = _P.sheet);
        canvas.drawCircle(
          p,
          jr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = today ? 1.8 : 1
            ..color = today
                ? _P.blue
                : future
                    ? _P.rule.withValues(alpha: 0.7)
                    : _P.inkSoft.withValues(alpha: 0.6),
        );
      }

      if (today) {
        canvas.drawCircle(
          p,
          jr + 4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.9
            ..color = _P.blue.withValues(alpha: 0.7),
        );
      }

      final tp = TextPainter(
        text: TextSpan(
          text: _letters[i],
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: done
                ? Colors.white
                : today
                    ? _P.blue
                    : _P.inkSoft,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _DialPainter old) =>
      old.progress != progress ||
      old.doneMask != doneMask ||
      old.futureMask != futureMask ||
      old.todayIndex != todayIndex;
}

// ============================================================
// 4. GAUGES
// ============================================================

class _Gauge extends StatelessWidget {
  final double value;
  final double target;
  final String label;
  final String sub;
  final IconData icon;

  const _Gauge({
    required this.value,
    required this.target,
    required this.label,
    required this.sub,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final progress =
        target <= 0 ? 0.0 : (value / target).clamp(0.0, 1.0).toDouble();

    return _Sheet(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 14),
      child: LayoutBuilder(
        builder: (context, box) {
          final d = math.min(92.0, box.maxWidth);
          return Column(
            children: [
              SizedBox(
                width: d,
                height: d,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: progress),
                  duration: const Duration(milliseconds: 1000),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, child) => CustomPaint(
                    painter: _GaugePainter(progress: v),
                    child: child,
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _CountUp(
                        value: value,
                        style: _serif(26, weight: FontWeight.w700, height: 1),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Icon(icon, color: _P.red, size: 14),
              const SizedBox(height: 6),
              Text(label.toUpperCase(),
                  style: _caps(9, color: _P.ink, spacing: 1.8)),
              const SizedBox(height: 3),
              Text(sub,
                  style: _caps(10,
                      spacing: 0, weight: FontWeight.w500, color: _P.inkSoft)),
            ],
          );
        },
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double progress;

  const _GaugePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;

    const start = 3 * math.pi / 4;
    const sweep = 3 * math.pi / 2;

    final rect = Rect.fromCircle(center: c, radius: r - 10);

    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = _P.rule,
    );

    if (progress > 0) {
      canvas.drawArc(
        rect,
        start,
        sweep * progress,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = _P.blue,
      );
    }

    const ticks = 21;
    for (var i = 0; i < ticks; i++) {
      final a = start + sweep * i / (ticks - 1);
      final major = i % 5 == 0;
      final r1 = r - 1;
      final r2 = r - (major ? 6 : 4);
      final lit = i / (ticks - 1) <= progress;
      canvas.drawLine(
        c + Offset(math.cos(a) * r1, math.sin(a) * r1),
        c + Offset(math.cos(a) * r2, math.sin(a) * r2),
        Paint()
          ..strokeWidth = major ? 1.4 : 0.8
          ..color = lit ? _P.ink : _P.ink.withValues(alpha: 0.28),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) => old.progress != progress;
}

// ============================================================
// 5. INSIGHTS
// ============================================================

class _InsightsSheet extends StatelessWidget {
  final List<double> barValues;
  final List<String> barLabels;
  final List<double> heat;
  final int heatToday;

  const _InsightsSheet({
    required this.barValues,
    required this.barLabels,
    required this.heat,
    required this.heatToday,
  });

  @override
  Widget build(BuildContext context) {
    final total = barValues.fold<double>(0, (a, b) => a + b);

    return _Sheet(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('LAST 7 DAYS', style: _caps(9, spacing: 2.4)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(fmtKg(total),
                  style: _serif(32, weight: FontWeight.w700, height: 1)),
              const SizedBox(width: 6),
              Text('kg lifted',
                  style: _caps(12,
                      spacing: 0, weight: FontWeight.w500, color: _P.inkSoft)),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 128,
            width: double.infinity,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, t, _) => CustomPaint(
                painter: _BarsPainter(
                  values: barValues,
                  labels: barLabels,
                  progress: t,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const _DashedRule(),
          const SizedBox(height: 18),
          Row(
            children: [
              Text('FIVE WEEKS', style: _caps(9, spacing: 2.4)),
              const Spacer(),
              Text('less',
                  style: _caps(10,
                      spacing: 0, weight: FontWeight.w500, color: _P.inkSoft)),
              const SizedBox(width: 6),
              for (final a in const [0.0, 0.35, 0.6, 1.0])
                Container(
                  width: 11,
                  height: 11,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: BoxDecoration(
                    color: a == 0
                        ? _P.sheet
                        : _P.blue.withValues(alpha: 0.15 + a * 0.75),
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: _P.rule),
                  ),
                ),
              const SizedBox(width: 3),
              Text('more',
                  style: _caps(10,
                      spacing: 0, weight: FontWeight.w500, color: _P.inkSoft)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: Center(child: Text(d, style: _caps(9, spacing: 0.5))),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 5 * 24.0 + 4 * 6.0,
            width: double.infinity,
            child: CustomPaint(
              painter: _HeatPainter(values: heat, todayIndex: heatToday),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final double progress;

  const _BarsPainter({
    required this.values,
    required this.labels,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0) return;

    const labelH = 20.0;
    const topPad = 18.0;
    final chartH = size.height - labelH - topPad;
    final maxV = values.fold<double>(0, math.max);

    final slot = size.width / n;
    final barW = math.min(26.0, slot * 0.46);

    // Guide lines (dashed) + baseline (solid pencil)
    for (var g = 0; g < 3; g++) {
      final y = topPad + chartH * g / 2;
      final line = Paint()
        ..strokeWidth = g == 2 ? 1.1 : 0.7
        ..color = _P.ink.withValues(alpha: g == 2 ? 0.5 : 0.16);

      if (g == 2) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      } else {
        for (var x = 0.0; x < size.width; x += 6) {
          canvas.drawLine(
              Offset(x, y), Offset(math.min(x + 2.5, size.width), y), line);
        }
      }
    }

    var peakIndex = 0;
    for (var i = 0; i < n; i++) {
      if (values[i] > values[peakIndex]) peakIndex = i;
    }

    for (var i = 0; i < n; i++) {
      final cx = slot * i + slot / 2;
      final v = values[i];
      final baseY = topPad + chartH;

      if (v <= 0 || maxV <= 0) {
        canvas.drawCircle(Offset(cx, baseY - 3), 1.8, Paint()..color = _P.rule);
      } else {
        final h = math.max(5.0, chartH * (v / maxV)) * progress;
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - barW / 2, baseY - h, barW, h),
          topLeft: const Radius.circular(5),
          topRight: const Radius.circular(5),
          bottomLeft: const Radius.circular(1),
          bottomRight: const Radius.circular(1),
        );

        canvas.drawRRect(
          rect,
          Paint()..color = i == peakIndex ? _P.red : _P.blue,
        );

        // Pencil hatching inside the bar
        canvas.save();
        canvas.clipRRect(rect);
        final hatch = Paint()
          ..strokeWidth = 0.8
          ..color = Colors.white.withValues(alpha: 0.22);
        for (var y = baseY; y > baseY - h - barW; y -= 6) {
          canvas.drawLine(
              Offset(cx - barW / 2, y), Offset(cx + barW / 2, y - barW), hatch);
        }
        canvas.restore();

        if (i == peakIndex && progress > 0.95) {
          final tp = TextPainter(
            text: TextSpan(
              text: fmtKg(v),
              style: _serif(11, color: _P.red, weight: FontWeight.w700),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(
              canvas, Offset(cx - tp.width / 2, baseY - h - tp.height - 3));
        }
      }

      final lp = TextPainter(
        text: TextSpan(
          text: i < labels.length ? labels[i] : '',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
            color: i == n - 1 ? _P.ink : _P.inkSoft,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lp.paint(canvas, Offset(cx - lp.width / 2, size.height - lp.height - 2));
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.progress != progress || old.values != values || old.labels != labels;
}

class _HeatPainter extends CustomPainter {
  final List<double> values;
  final int todayIndex;

  const _HeatPainter({required this.values, required this.todayIndex});

  @override
  void paint(Canvas canvas, Size size) {
    const rows = 5;
    const cols = 7;
    const gap = 6.0;
    const cellH = 24.0;

    final cellW = (size.width - gap * (cols - 1)) / cols;

    for (var i = 0; i < rows * cols && i < values.length; i++) {
      final row = i ~/ cols;
      final col = i % cols;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(col * (cellW + gap), row * (cellH + gap), cellW, cellH),
        const Radius.circular(6),
      );

      final v = values[i];
      final future = i > todayIndex;

      if (v <= 0) {
        canvas.drawRRect(
          rect,
          Paint()..color = future ? _P.sheet.withValues(alpha: 0.5) : _P.sheet,
        );
        canvas.drawRRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = _P.rule.withValues(alpha: future ? 0.5 : 1),
        );
      } else {
        // Pencil-shaded: ink blue, darker with more volume
        canvas.drawRRect(
          rect,
          Paint()..color = _P.blue.withValues(alpha: 0.18 + 0.72 * v),
        );
      }

      if (i == todayIndex) {
        canvas.drawRRect(
          rect.inflate(2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = _P.red,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HeatPainter old) =>
      old.values != values || old.todayIndex != todayIndex;
}

// ============================================================
// 6. BODY & GOAL
// ============================================================

class _BodySheet extends StatelessWidget {
  final List<double> trend;
  final double? current;
  final double? delta;
  final String goal;

  const _BodySheet({
    required this.trend,
    required this.current,
    required this.delta,
    required this.goal,
  });

  @override
  Widget build(BuildContext context) {
    final low = trend.isEmpty ? null : trend.reduce(math.min);
    final high = trend.isEmpty ? null : trend.reduce(math.max);

    return _Sheet(
      tape: true,
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('BODY WEIGHT', style: _caps(9, spacing: 2.4)),
                    const SizedBox(height: 8),
                    if (current == null)
                      Text('—', style: _serif(40, color: _P.inkSoft))
                    else
                      Text('${fmtKg(current!)} kg',
                          style:
                              _serif(40, weight: FontWeight.w700, height: 1)),
                  ],
                ),
              ),
              if (delta != null && delta != 0) _DeltaPill(delta: delta!),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 92,
            width: double.infinity,
            child: trend.length < 2
                ? Center(
                    child: Text(
                      'Your trend appears after two entries.\nLog your weight in Progress.',
                      textAlign: TextAlign.center,
                      style: _caps(12,
                          spacing: 0,
                          weight: FontWeight.w500,
                          color: _P.inkSoft),
                    ),
                  )
                : TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1000),
                    curve: Curves.easeInOutCubic,
                    builder: (context, t, _) => CustomPaint(
                      painter: _TrendPainter(values: trend, progress: t),
                    ),
                  ),
          ),
          if (low != null && high != null && trend.length >= 2) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('LOW ${fmtKg(low)}', style: _caps(9, spacing: 1.6)),
                Text('${trend.length} ENTRIES', style: _caps(9, spacing: 1.6)),
                Text('HIGH ${fmtKg(high)}', style: _caps(9, spacing: 1.6)),
              ],
            ),
          ],
          const SizedBox(height: 18),
          const _DashedRule(),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _P.blue.withValues(alpha: 0.6)),
                ),
                child:
                    const Icon(Icons.flag_outlined, color: _P.blue, size: 18),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('FITNESS GOAL', style: _caps(9, spacing: 2.4)),
                    const SizedBox(height: 4),
                    Text(
                      goal,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _serif(19, weight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeltaPill extends StatelessWidget {
  final double delta;

  const _DeltaPill({required this.delta});

  @override
  Widget build(BuildContext context) {
    final down = delta < 0;
    final color = down ? _P.green : _P.amber;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            down ? Icons.south_east_rounded : Icons.north_east_rounded,
            color: color,
            size: 13,
          ),
          const SizedBox(width: 4),
          Text(
            '${delta > 0 ? '+' : ''}${fmtKg(delta)} kg',
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> values;
  final double progress;

  const _TrendPainter({required this.values, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;

    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final range = maxValue - minValue;

    const pad = 10.0;
    final usable = size.height - pad * 2;
    final dx = size.width / (values.length - 1);

    for (var g = 0; g < 3; g++) {
      final y = pad + usable * g / 2;
      final guide = Paint()
        ..strokeWidth = 0.7
        ..color = _P.ink.withValues(alpha: 0.16);
      for (var x = 0.0; x < size.width; x += 6) {
        canvas.drawLine(
            Offset(x, y), Offset(math.min(x + 2.5, size.width), y), guide);
      }
    }

    final points = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(
          i * dx,
          range == 0
              ? size.height / 2
              : size.height - pad - ((values[i] - minValue) / range) * usable,
        ),
    ];

    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final prev = points[i - 1];
      final cur = points[i];
      final mid = Offset((prev.dx + cur.dx) / 2, (prev.dy + cur.dy) / 2);
      line.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
    }
    line.lineTo(points.last.dx, points.last.dy);

    final fill = Path.from(line)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();

    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(
          0, 0, size.width * progress.clamp(0.0, 1.0).toDouble(), size.height),
    );

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _P.blue.withValues(alpha: 0.22),
            _P.blue.withValues(alpha: 0)
          ],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _P.blue,
    );

    for (var i = 0; i < points.length - 1; i++) {
      canvas.drawCircle(points[i], 2.4, Paint()..color = _P.ink);
    }

    // Last point: circled in red pen
    final last = points.last;
    canvas.drawCircle(last, 7, Paint()..color = _P.sheet);
    canvas.drawCircle(
      last,
      7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = _P.red,
    );
    canvas.drawCircle(last, 3, Paint()..color = _P.red);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.progress != progress || old.values != values;
}

// ============================================================
// 7. PERSONAL BESTS — index cards
// ============================================================

class _RecordData {
  final String name;
  final double value;

  const _RecordData(this.name, this.value);
}

class _RecordDeck extends StatefulWidget {
  final List<_RecordData> records;

  const _RecordDeck({required this.records});

  @override
  State<_RecordDeck> createState() => _RecordDeckState();
}

class _RecordDeckState extends State<_RecordDeck> {
  final PageController _pages = PageController(viewportFraction: 0.76);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.records.length;

    return SizedBox(
      height: 208,
      child: PageView.builder(
        controller: _pages,
        padEnds: false,
        physics: const BouncingScrollPhysics(),
        itemCount: count,
        itemBuilder: (context, index) {
          return AnimatedBuilder(
            animation: _pages,
            builder: (context, child) {
              var page = 0.0;
              if (_pages.hasClients && _pages.position.haveDimensions) {
                page = (_pages.page ?? 0) - index;
              } else {
                page = -index.toDouble();
              }
              final scale = (1 - page.abs() * 0.06).clamp(0.9, 1.0).toDouble();
              return Transform.scale(
                scale: scale,
                alignment: Alignment.centerLeft,
                child: child,
              );
            },
            child: Padding(
              padding: const EdgeInsets.only(right: 16, bottom: 14, top: 2),
              child: _RecordCard(rank: index + 1, data: widget.records[index]),
            ),
          );
        },
      ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  final int rank;
  final _RecordData data;

  const _RecordCard({required this.rank, required this.data});

  @override
  Widget build(BuildContext context) {
    final first = rank == 1;

    return _Sheet(
      ruled: true,
      radius: 10,
      borderColor: first ? _P.red.withValues(alpha: 0.7) : null,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                _two(rank),
                style: TextStyle(
                  fontFamily: 'serif',
                  fontFamilyFallback: _serifFallback,
                  fontSize: 52,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 1.2
                    ..color = _P.red.withValues(alpha: first ? 0.95 : 0.5),
                ),
              ),
              const Spacer(),
              if (first)
                const Icon(Icons.workspace_premium_rounded,
                    color: _P.red, size: 26),
            ],
          ),
          const Spacer(),
          Text(
            data.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _P.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(fmtKg(data.value),
                  style: _serif(28, weight: FontWeight.w700, height: 1)),
              const SizedBox(width: 5),
              Text('kg',
                  style: _caps(11,
                      spacing: 0, weight: FontWeight.w500, color: _P.inkSoft)),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 8. THE LEDGER
// ============================================================

class _LedgerEntry {
  final String name;
  final String meta;
  final String volume;

  const _LedgerEntry({
    required this.name,
    required this.meta,
    required this.volume,
  });
}

class _Ledger extends StatelessWidget {
  final List<_LedgerEntry> entries;

  const _Ledger({required this.entries});

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            _LedgerRow(index: i, entry: entries[i]),
            if (i != entries.length - 1) const _DashedRule(alpha: 0.5),
          ],
        ],
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  final int index;
  final _LedgerEntry entry;

  const _LedgerRow({required this.index, required this.entry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              _roman(index),
              style: _serif(14,
                  color: _P.red,
                  style: FontStyle.italic,
                  weight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _serif(18, weight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 4),
                        child: SizedBox(
                          height: 4,
                          child: CustomPaint(painter: _DotsPainter()),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      entry.volume,
                      style:
                          _serif(18, weight: FontWeight.w700, color: _P.blue),
                    ),
                    const SizedBox(width: 3),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text('kg',
                          style: _caps(10,
                              spacing: 0,
                              weight: FontWeight.w500,
                              color: _P.inkSoft)),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  entry.meta,
                  style: _caps(11,
                      spacing: 0, weight: FontWeight.w500, color: _P.inkSoft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _P.ink.withValues(alpha: 0.4);
    for (var x = 1.0; x < size.width; x += 5) {
      canvas.drawCircle(Offset(x, size.height - 1), 0.8, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter old) => false;
}

// ============================================================
// FOOTER
// ============================================================

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 40),
          child: _DashedRule(),
        ),
        const SizedBox(height: 16),
        Text('BECOME MORE.',
            style:
                _caps(11, color: _P.ink, spacing: 5, weight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('EVOLVE  ·  FIELD NOTES', style: _caps(8, spacing: 3)),
      ],
    );
  }
}
