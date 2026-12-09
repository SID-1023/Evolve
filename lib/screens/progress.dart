import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data.dart';

// ============================================================
// EVOLVE — PROGRESS  ·  "FIELD NOTES"  (paper edition)
//
// Same data, same charts (fl_chart), same logging flow — only the
// visual layer changed: warm paper, ink, tape, stamps, pen colours.
//
// Self-contained styling. It no longer needs core/theme.dart.
// It still needs core/data.dart:
//   weightsProvider, historyProvider, bestOneRms(), totalWorkouts(),
//   totalVolume(), totalCompletedSets(), totalTrainingSeconds(),
//   exById, fmtKg(), fmtMin()
//
// Motion:
//   • Sections reveal in a stagger, overview cards pop in with a tilt
//   • Scribble underlines draw themselves
//   • Weight line draws left → right, volume bars grow one by one
//   • Numbers count up, record bars fill like a marker
//   • Medal stamps for the top three records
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
  static const orange = Color(0xFFD9822B);
  static const purple = Color(0xFF7A5A9E);
  static const teal = Color(0xFF2E8B87);
  static const pink = Color(0xFFC95C86);
  static const gold = Color(0xFFC9A227);
  static const silver = Color(0xFF8D959D);
  static const bronze = Color(0xFFB0703A);
  static const shadow = Color(0x243B2F1A);

  static const barColors = [blue, teal, green, orange, purple, pink];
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
  Color color = _P.inkSoft,
  FontWeight weight = FontWeight.w500,
  double height = 1.4,
}) =>
    TextStyle(
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
    );

// ============================================================
// SCREEN
// ============================================================

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weights = ref.watch(weightsProvider);
    final history = ref.watch(historyProvider);

    final volumes = history
        .take(8)
        .toList()
        .reversed
        .map((session) => session.volume)
        .toList();

    final records = bestOneRms(history).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final totalWorkoutsCount = totalWorkouts(history);
    final totalVolumeLifted = totalVolume(history);
    final completedSets = totalCompletedSets(history);
    final trainingTime = totalTrainingSeconds(history);

    final latestWeight = weights.isNotEmpty ? weights.last : null;
    final firstWeight = weights.isNotEmpty ? weights.first : null;

    final weightChange = latestWeight != null && firstWeight != null
        ? latestWeight - firstWeight
        : null;

    final maxVolume = volumes.isEmpty ? 0.0 : volumes.reduce(math.max);
    final topRecord = records.isEmpty ? 0.0 : records.first.value.toDouble();

    // Staggered entrance: each section fades + slides in after the previous.
    var order = 0;
    Widget reveal(Widget child, {double scaleFrom = 1.0}) {
      final step = order < 12 ? order : 12;
      order++;
      return _Reveal(
        delay: Duration(milliseconds: 65 * step),
        scaleFrom: scaleFrom,
        child: child,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: _PaperBackground(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 40),
          children: [
            // ======================================================
            // HEADER
            // ======================================================
            reveal(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('FIELD NOTES  ·  PROGRESS',
                            style: _caps(10, color: _P.red, spacing: 2.8)),
                        const SizedBox(height: 6),
                        Text('Your Progress',
                            style: _serif(36,
                                weight: FontWeight.w700, height: 1.05)),
                        const SizedBox(height: 6),
                        const _Scribble(width: 110, color: _P.blue),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const _TrophyStamp(),
                ],
              ),
            ),
            const SizedBox(height: 12),
            reveal(
              Text(
                'Every workout brings you closer to your goals.',
                style: _serif(15,
                    style: FontStyle.italic, color: _P.inkSoft, height: 1.4),
              ),
            ),
            const SizedBox(height: 26),

            // ======================================================
            // OVERVIEW STATISTICS
            // ======================================================
            reveal(const _H('Training overview', eyebrow: 'THE TOTALS')),

            Row(
              children: [
                Expanded(
                  child: reveal(
                    scaleFrom: 0.9,
                    _OverviewCard(
                      icon: Icons.fitness_center_rounded,
                      label: 'Workouts',
                      value: totalWorkoutsCount.toDouble(),
                      format: (v) => '${v.round()}',
                      color: _P.red,
                      tilt: -0.012,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: reveal(
                    scaleFrom: 0.9,
                    _OverviewCard(
                      icon: Icons.check_circle_outline_rounded,
                      label: 'Sets completed',
                      value: completedSets.toDouble(),
                      format: (v) => '${v.round()}',
                      color: _P.green,
                      tilt: 0.012,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: reveal(
                    scaleFrom: 0.9,
                    _OverviewCard(
                      icon: Icons.monitor_weight_outlined,
                      label: 'Total volume',
                      value: totalVolumeLifted.toDouble(),
                      format: _formatVolume,
                      color: _P.blue,
                      tilt: 0.01,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: reveal(
                    scaleFrom: 0.9,
                    _OverviewCard(
                      icon: Icons.timer_outlined,
                      label: 'Training time',
                      value: trainingTime.toDouble(),
                      format: (v) => fmtMin(v.round()),
                      color: _P.orange,
                      tilt: -0.01,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 40),

            // ======================================================
            // BODY WEIGHT
            // ======================================================
            reveal(
              _H(
                'Body weight',
                eyebrow: 'TRACK CHANGES OVER TIME',
                trailing: _LogButton(onTap: () => _addWeight(context)),
              ),
            ),

            reveal(
              _Sheet(
                tape: true,
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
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
                              Text('CURRENT WEIGHT',
                                  style: _caps(9, spacing: 2.4)),
                              const SizedBox(height: 6),
                              if (latestWeight == null)
                                Text('-- kg',
                                    style: _serif(38,
                                        weight: FontWeight.w700,
                                        height: 1,
                                        color: _P.inkSoft))
                              else
                                _CountUp(
                                  value: latestWeight,
                                  format: (v) => '${fmtKg(v)} kg',
                                  style: _serif(38,
                                      weight: FontWeight.w700, height: 1),
                                ),
                            ],
                          ),
                        ),
                        if (weightChange != null && weights.length > 1)
                          _WeightChange(change: weightChange),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 160,
                      child: weights.length < 2
                          ? const _ChartEmptyState(
                              message:
                                  'Log at least 2 entries to see your trend.',
                            )
                          : TweenAnimationBuilder<double>(
                              // Line draws itself from left to right.
                              tween: Tween<double>(begin: 0, end: 1),
                              duration: const Duration(milliseconds: 1500),
                              curve: const Interval(
                                0.2,
                                1.0,
                                curve: Curves.easeInOutCubic,
                              ),
                              builder: (context, t, child) => ClipRect(
                                clipper: _RevealClipper(t),
                                child: child,
                              ),
                              child: LineChart(
                                LineChartData(
                                  minX: 0,
                                  maxX: (weights.length - 1).toDouble(),
                                  gridData: FlGridData(
                                    show: true,
                                    drawVerticalLine: false,
                                    horizontalInterval:
                                        _weightInterval(weights),
                                    getDrawingHorizontalLine: (_) => FlLine(
                                      color: _P.ink.withValues(alpha: 0.18),
                                      strokeWidth: 0.8,
                                      dashArray: const [4, 4],
                                    ),
                                  ),
                                  titlesData: const FlTitlesData(show: false),
                                  borderData: FlBorderData(show: false),
                                  lineTouchData: LineTouchData(
                                    touchTooltipData: LineTouchTooltipData(
                                      getTooltipItems: (spots) =>
                                          spots.map((spot) {
                                        return LineTooltipItem(
                                          '${fmtKg(spot.y)} kg',
                                          const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                  lineBarsData: [
                                    LineChartBarData(
                                      spots: [
                                        for (var i = 0; i < weights.length; i++)
                                          FlSpot(i.toDouble(), weights[i]),
                                      ],
                                      isCurved: true,
                                      curveSmoothness: 0.25,
                                      color: _P.blue,
                                      barWidth: 3,
                                      isStrokeCapRound: true,
                                      dotData: FlDotData(
                                        show: weights.length <= 12,
                                        getDotPainter: (spot, _, __, index) {
                                          final last =
                                              index == weights.length - 1;
                                          return FlDotCirclePainter(
                                            radius: last ? 5 : 3,
                                            color: last ? _P.red : _P.ink,
                                            strokeWidth: last ? 2 : 1.2,
                                            strokeColor:
                                                last ? _P.sheet : _P.sheet,
                                          );
                                        },
                                      ),
                                      belowBarData: BarAreaData(
                                        show: true,
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            _P.blue.withValues(alpha: 0.24),
                                            _P.blue.withValues(alpha: 0.0),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                    if (weights.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const _DashedRule(),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            '${weights.length} WEIGHT ENTRIES',
                            style: _caps(9, spacing: 1.6),
                          ),
                          const Spacer(),
                          if (weights.length > 1)
                            Text(
                              'FIRST: ${fmtKg(firstWeight!)} KG',
                              style: _caps(9, spacing: 1.6),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 44),

            // ======================================================
            // TRAINING VOLUME CHART
            // ======================================================
            reveal(
              const _H(
                'Training volume',
                eyebrow: 'YOUR LAST 8 SESSIONS',
              ),
            ),

            reveal(
              _Sheet(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (volumes.isEmpty)
                      Text('-- kg',
                          style: _serif(32,
                              weight: FontWeight.w700,
                              height: 1,
                              color: _P.inkSoft))
                    else
                      _CountUp(
                        value: volumes.fold<double>(0, (a, b) => a + b),
                        format: (v) => '${_formatVolume(v)} kg',
                        style: _serif(32, weight: FontWeight.w700, height: 1),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'Combined volume across displayed sessions',
                      style: _serif(13,
                          style: FontStyle.italic, color: _P.inkSoft),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 160,
                      child: volumes.isEmpty
                          ? const _ChartEmptyState(
                              message: 'Complete a workout to see your volume.',
                            )
                          : TweenAnimationBuilder<double>(
                              // Bars grow up one after another.
                              tween: Tween<double>(begin: 0, end: 1),
                              duration: const Duration(milliseconds: 1400),
                              curve: const Interval(0.15, 1.0),
                              builder: (context, t, _) {
                                final n = volumes.length;

                                double progress(int i) {
                                  final p = (t * (1 + 0.15 * n) - 0.15 * i)
                                      .clamp(0.0, 1.0);
                                  return Curves.easeOutCubic.transform(p);
                                }

                                return BarChart(
                                  BarChartData(
                                    alignment: BarChartAlignment.spaceAround,
                                    // Fixed axis so bars don't rescale mid-animation.
                                    minY: 0,
                                    maxY: maxVolume > 0 ? maxVolume * 1.2 : 1,
                                    gridData: const FlGridData(show: false),
                                    titlesData: FlTitlesData(
                                      topTitles: const AxisTitles(
                                        sideTitles:
                                            SideTitles(showTitles: false),
                                      ),
                                      rightTitles: const AxisTitles(
                                        sideTitles:
                                            SideTitles(showTitles: false),
                                      ),
                                      leftTitles: const AxisTitles(
                                        sideTitles:
                                            SideTitles(showTitles: false),
                                      ),
                                      bottomTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          reservedSize: 25,
                                          getTitlesWidget: (value, meta) {
                                            final index = value.toInt();

                                            if (index < 0 || index >= n) {
                                              return const SizedBox.shrink();
                                            }

                                            return Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 8),
                                              child: Text(
                                                '${index + 1}',
                                                style: _serif(
                                                  12,
                                                  style: FontStyle.italic,
                                                  weight: FontWeight.w700,
                                                  color: index == n - 1
                                                      ? _P.red
                                                      : _P.inkSoft,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    borderData: FlBorderData(
                                      show: true,
                                      border: Border(
                                        bottom: BorderSide(
                                          color: _P.ink.withValues(alpha: 0.45),
                                          width: 1,
                                        ),
                                      ),
                                    ),
                                    barTouchData: BarTouchData(
                                      touchTooltipData: BarTouchTooltipData(
                                        getTooltipItem:
                                            (group, groupIndex, rod, rodIndex) {
                                          return BarTooltipItem(
                                            '${fmtKg(volumes[groupIndex])} kg',
                                            const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 11,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    barGroups: [
                                      for (var i = 0; i < n; i++)
                                        BarChartGroupData(
                                          x: i,
                                          barRods: [
                                            BarChartRodData(
                                              toY: math.max(
                                                volumes[i] * progress(i),
                                                0.01,
                                              ),
                                              // Pen colours; latest session in red.
                                              color: i == n - 1
                                                  ? _P.red
                                                  : _P.barColors[
                                                      i % _P.barColors.length],
                                              width: 18,
                                              borderRadius:
                                                  const BorderRadius.vertical(
                                                top: Radius.circular(5),
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                    if (volumes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('OLDER', style: _caps(9, spacing: 1.6)),
                          Text('NEWER',
                              style: _caps(9, color: _P.red, spacing: 1.6)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 44),

            // ======================================================
            // PERSONAL RECORDS
            // ======================================================
            reveal(
              _H(
                'Personal records',
                eyebrow: 'ESTIMATED ONE-REP MAX',
                trailing: Text(
                  '${records.length} RECORDS',
                  style: _caps(9, spacing: 1.6),
                ),
              ),
            ),

            if (records.isEmpty)
              reveal(
                _Sheet(
                  ruled: true,
                  tape: true,
                  radius: 10,
                  padding: const EdgeInsets.symmetric(vertical: 30),
                  child: const _EmptyRecords(),
                ),
              )
            else
              for (var i = 0; i < records.length; i++)
                reveal(
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _RecordCard(
                      rank: i,
                      name: exerciseNameForId(
                        records[i].key,
                        history: history,
                      ),
                      value: records[i].value.toDouble(),
                      topValue: topRecord,
                    ),
                  ),
                ),

            const SizedBox(height: 28),

            reveal(const _Footer()),
          ],
        ),
      ),
    );
  }

  void _addWeight(BuildContext context) {
    HapticFeedback.selectionClick();
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Log body weight',
      barrierColor: const Color(0xAA2B2A28),
      transitionDuration: const Duration(milliseconds: 320),
      transitionBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (context, _, __) => const _LogWeightDialog(),
    );
  }

  String _formatVolume(double volume) {
    if (volume >= 1000000) {
      return '${(volume / 1000000).toStringAsFixed(1)}M';
    }

    if (volume >= 1000) {
      return '${(volume / 1000).toStringAsFixed(1)}K';
    }

    return volume.toStringAsFixed(0);
  }

  double _weightInterval(List<double> values) {
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final range = max - min;

    if (range <= 0) return 1;
    return range / 3;
  }
}

// ============================================================
// LOG WEIGHT DIALOG
// (stateful so it owns and disposes its own controller safely)
// ============================================================

class _LogWeightDialog extends ConsumerStatefulWidget {
  const _LogWeightDialog();

  @override
  ConsumerState<_LogWeightDialog> createState() => _LogWeightDialogState();
}

class _LogWeightDialogState extends ConsumerState<_LogWeightDialog> {
  final TextEditingController controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: _body(13, color: _P.sheet)),
          backgroundColor: _P.ink,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  void _save() {
    final weight = double.tryParse(controller.text.trim());

    if (weight == null || weight <= 0 || weight > 500) {
      HapticFeedback.lightImpact();
      _snack('Enter a valid body weight.');
      return;
    }

    ref.read(weightsProvider.notifier).add(weight);
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
    _snack('Body weight logged successfully.');
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1.1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: _P.ink),
        child: _Sheet(
          ruled: true,
          tape: true,
          radius: 10,
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('NEW ENTRY', style: _caps(10, color: _P.red, spacing: 3)),
              const SizedBox(height: 6),
              Text('Log body weight',
                  style: _serif(28, weight: FontWeight.w700, height: 1.1)),
              const SizedBox(height: 6),
              const _Scribble(width: 90, color: _P.teal),
              const SizedBox(height: 18),
              TextField(
                controller: controller,
                autofocus: true,
                cursorColor: _P.blue,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onSubmitted: (_) => _save(),
                style: _body(16, color: _P.ink, weight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: 'Enter weight in kg',
                  hintStyle:
                      _body(14, color: _P.inkSoft.withValues(alpha: 0.7)),
                  prefixIcon: const Icon(Icons.monitor_weight_outlined,
                      color: _P.teal, size: 21),
                  suffixText: 'KG',
                  suffixStyle: _caps(11, color: _P.teal, spacing: 1.6),
                  filled: true,
                  fillColor: _P.paper,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                  border: border(_P.rule),
                  enabledBorder: border(_P.rule),
                  focusedBorder: border(_P.teal, 1.8),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _PaperButton(
                      label: 'Cancel',
                      ghost: true,
                      onTap: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PaperButton(
                      label: 'Save weight',
                      onTap: _save,
                    ),
                  ),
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
// PROGRESS WIDGETS
// ============================================================

class _OverviewCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final double value;
  final String Function(double) format;
  final Color color;
  final double tilt;

  const _OverviewCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.format,
    required this.color,
    required this.tilt,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: tilt,
      child: _Sheet(
        radius: 12,
        color: Color.alphaBlend(color.withValues(alpha: 0.07), _P.sheet),
        borderColor: color.withValues(alpha: 0.45),
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.6)),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 14),
            _CountUp(
              value: value,
              format: format,
              maxLines: 1,
              style: _serif(26, weight: FontWeight.w700, height: 1),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: 44,
              height: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _caps(9, spacing: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeightChange extends StatelessWidget {
  final double change;

  const _WeightChange({required this.change});

  @override
  Widget build(BuildContext context) {
    final isDown = change < 0;
    final color = isDown ? _P.green : _P.orange;

    // Pops in shortly after the card appears, like a stamp.
    return _Reveal(
      delay: const Duration(milliseconds: 600),
      dy: 0,
      scaleFrom: 0.6,
      curve: Curves.easeOutBack,
      child: Transform.rotate(
        angle: -0.05,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
            border:
                Border.all(color: color.withValues(alpha: 0.75), width: 1.4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isDown
                    ? Icons.trending_down_rounded
                    : Icons.trending_up_rounded,
                color: color,
                size: 16,
              ),
              const SizedBox(width: 4),
              Text(
                '${change > 0 ? '+' : ''}${fmtKg(change)} kg',
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChartEmptyState extends StatelessWidget {
  final String message;

  const _ChartEmptyState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Pulse(
            child: Icon(Icons.show_chart_rounded, color: _P.blue, size: 30),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: _serif(13, style: FontStyle.italic, color: _P.inkSoft),
          ),
        ],
      ),
    );
  }
}

class _EmptyRecords extends StatelessWidget {
  const _EmptyRecords();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _Pulse(
          child: Icon(Icons.emoji_events_outlined, color: _P.gold, size: 36),
        ),
        const SizedBox(height: 10),
        Text('No personal records yet',
            style: _serif(20, weight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          'Complete workouts to build your strength records.',
          textAlign: TextAlign.center,
          style: _body(12),
        ),
      ],
    );
  }
}

/// A ruled index card for one record, with medal colours for the top three
/// and a marker bar that fills relative to the best lift.
class _RecordCard extends StatelessWidget {
  final int rank;
  final String name;
  final double value;
  final double topValue;

  const _RecordCard({
    required this.rank,
    required this.name,
    required this.value,
    required this.topValue,
  });

  @override
  Widget build(BuildContext context) {
    final medal = rank == 0
        ? _P.gold
        : rank == 1
            ? _P.silver
            : rank == 2
                ? _P.bronze
                : null;
    final tint = medal ?? _P.blue;
    final frac = topValue <= 0 ? 0.0 : (value / topValue).clamp(0.0, 1.0);

    return _Sheet(
      ruled: true,
      radius: 10,
      borderColor: medal?.withValues(alpha: 0.75),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  '${(rank + 1).toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontFamilyFallback: _serifFallback,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    height: 1,
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 1.2
                      ..color =
                          tint.withValues(alpha: medal != null ? 0.95 : 0.6),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _serif(16, weight: FontWeight.w600, height: 1.2),
                ),
              ),
              const SizedBox(width: 8),
              _CountUp(
                value: value,
                format: (v) => '${fmtKg(v)} kg',
                style: _serif(17, weight: FontWeight.w700, color: tint),
              ),
              if (medal != null) ...[
                const SizedBox(width: 8),
                _MedalStamp(color: medal, rank: rank),
              ],
            ],
          ),
          const SizedBox(height: 10),
          // Marker bar relative to the best lift
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: frac),
            duration: Duration(milliseconds: 900 + rank * 80),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => Container(
              height: 5,
              margin: const EdgeInsets.only(left: 44),
              decoration: BoxDecoration(
                color: _P.rule.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(3),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: v,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MedalStamp extends StatelessWidget {
  final Color color;
  final int rank;

  const _MedalStamp({required this.color, required this.rank});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: rank.isEven ? -0.2 : 0.18,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.14),
          border: Border.all(color: color, width: 1.6),
        ),
        child: Icon(
          rank == 0 ? Icons.workspace_premium_rounded : Icons.star_rounded,
          color: color,
          size: 15,
        ),
      ),
    );
  }
}

class _LogButton extends StatelessWidget {
  final VoidCallback onTap;

  const _LogButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _P.red.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _P.red.withValues(alpha: 0.7), width: 1.3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add_rounded, color: _P.red, size: 16),
            const SizedBox(width: 4),
            Text('LOG WEIGHT',
                style: _caps(10,
                    color: _P.red, spacing: 1.4, weight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

class _PaperButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool ghost;

  const _PaperButton({
    required this.label,
    required this.onTap,
    this.ghost = false,
  });

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: onTap,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: ghost ? Colors.transparent : _P.red,
          borderRadius: BorderRadius.circular(14),
          border: ghost
              ? Border.all(color: _P.ink.withValues(alpha: 0.65), width: 1.3)
              : null,
          boxShadow: ghost
              ? null
              : const [
                  BoxShadow(
                      color: _P.shadow, blurRadius: 8, offset: Offset(0, 4)),
                ],
        ),
        alignment: Alignment.center,
        child: Text(
          label.toUpperCase(),
          style: _caps(11,
              color: ghost ? _P.ink : Colors.white,
              spacing: 1.8,
              weight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// Section heading: red eyebrow, serif title, drawing scribble.
class _H extends StatelessWidget {
  final String title;
  final String eyebrow;
  final Widget? trailing;

  const _H(this.title, {required this.eyebrow, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(eyebrow, style: _caps(10, color: _P.red, spacing: 2.6)),
                const SizedBox(height: 4),
                Text(title, style: _serif(28, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                const _Scribble(width: 90, color: _P.blue),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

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
        const SizedBox(height: 14),
        Text('KEEP GOING.',
            style:
                _caps(11, color: _P.ink, spacing: 5, weight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('EVOLVE  ·  FIELD NOTES', style: _caps(8, spacing: 3)),
      ],
    );
  }
}

/// Round stamp with a trophy that drops in at the top right.
class _TrophyStamp extends StatefulWidget {
  const _TrophyStamp();

  @override
  State<_TrophyStamp> createState() => _TrophyStampState();
}

class _TrophyStampState extends State<_TrophyStamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 450), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = _c.value;
        final scale = 2.0 - 1.0 * Curves.elasticOut.transform(t);
        final angle = -0.14 + (1 - Curves.easeOutCubic.transform(t)) * 0.45;
        return Opacity(
          opacity: Curves.easeOut.transform(math.min(1.0, t * 3)),
          child: Transform.rotate(
            angle: angle,
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
      child: SizedBox(
        width: 62,
        height: 62,
        child: CustomPaint(
          painter: const _StampRingPainter(),
          child: const Center(
            child: Icon(Icons.emoji_events_rounded, color: _P.red, size: 28),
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
// PAPER PIECES
// ============================================================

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
        const Positioned(top: -9, left: 26, child: _Tape(angle: -0.08)),
        const Positioned(top: -9, right: 26, child: _Tape(angle: 0.06)),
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

class _DashedRule extends StatelessWidget {
  const _DashedRule();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter()),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..strokeWidth = 1
      ..color = _P.inkSoft.withValues(alpha: 0.3);
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
          Offset(x, 0), Offset(math.min(x + 3.5, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => false;
}

/// Hand-drawn wavy underline that draws itself.
class _Scribble extends StatefulWidget {
  final double width;
  final Color color;

  const _Scribble({this.width = 90, this.color = _P.blue});

  @override
  State<_Scribble> createState() => _ScribbleState();
}

class _ScribbleState extends State<_Scribble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: 8,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(
          painter: _ScribblePainter(
            t: Curves.easeInOut.transform(_c.value),
            color: widget.color,
          ),
        ),
      ),
    );
  }
}

class _ScribblePainter extends CustomPainter {
  final double t;
  final Color color;

  const _ScribblePainter({required this.t, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, 4);
    var i = 0;
    for (var x = 0.0; x < size.width; x += 10) {
      path.quadraticBezierTo(x + 5, i.isEven ? 0 : 8, x + 10, 4);
      i++;
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.9);

    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ScribblePainter old) =>
      old.t != t || old.color != color;
}

// ============================================================
// ANIMATED HELPERS
// ============================================================

/// Number that counts up on first show and animates to new values later.
class _CountUp extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle style;
  final int? maxLines;

  const _CountUp({
    required this.value,
    required this.format,
    required this.style,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 1000),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(
        format(v),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}

/// Clips a widget to the left [fraction] of its width (line "draw-in").
class _RevealClipper extends CustomClipper<Rect> {
  final double fraction;

  const _RevealClipper(this.fraction);

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_RevealClipper oldClipper) =>
      oldClipper.fraction != fraction;
}

/// Fades, slides and (optionally) scales its child in after [delay].
class _Reveal extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final double dy;
  final double scaleFrom;
  final Curve curve;

  const _Reveal({
    required this.child,
    this.delay = Duration.zero,
    this.dy = 24,
    this.scaleFrom = 1.0,
    this.curve = Curves.easeOutCubic,
  });

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late final Animation<double> _animation = CurvedAnimation(
    parent: _controller,
    curve: widget.curve,
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final t = _animation.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - t) * widget.dy),
            child: Transform.scale(
              scale: widget.scaleFrom + (1 - widget.scaleFrom) * t,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Gentle looping heartbeat.
class _Pulse extends StatefulWidget {
  final Widget child;

  const _Pulse({required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween<double>(begin: 1.0, end: 1.12).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: widget.child,
    );
  }
}

/// Shrinks slightly while a finger is down on it.
class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _Pressable({required this.child, this.onTap});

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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
