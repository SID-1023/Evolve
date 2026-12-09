import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data.dart';

// ============================================================
// EVOLVE — ONBOARDING  ·  "FIELD NOTES"  (paper edition)
//
// Same steps, same validation, same data — only the visual layer
// changed: warm paper, ink, tape, stamps, highlighter colours.
//
// Self-contained styling. It no longer needs core/theme.dart.
// It still needs core/data.dart:
//   goals, levels, trainingModes, Profile, profileProvider,
//   weightsProvider
//
// New motion:
//   • Stamp drops onto the header (bounce + tilt)
//   • Pen-drawn scribble underlines that draw themselves
//   • Highlighter sweep behind headings
//   • Coloured progress segments that fill like a marker
//   • Chips / cards that "stamp" a check when selected
//   • Week bars that spring up in pen colours
//   • Soft drifting doodles in the background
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
  static const orange = Color(0xFFD9822B);
  static const purple = Color(0xFF7A5A9E);
  static const teal = Color(0xFF2E8B87);
  static const pink = Color(0xFFC95C86);
  static const shadow = Color(0x243B2F1A);

  /// Pen / highlighter colours cycled through chips, bars and cards.
  static const accents = [red, blue, green, orange, purple, teal, pink];
}

Color _accent(int i) => _P.accents[i % _P.accents.length];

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
  double height = 1.5,
}) =>
    TextStyle(
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
    );

const _romans = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII'];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<OnboardingScreen> {
  // ============================================================
  // STATE
  // ============================================================

  int step = 0;

  /// Direction of the last step change (drives the slide animation).
  bool _forward = true;

  final name = TextEditingController();
  final weight = TextEditingController(text: '70');

  String goal = goals.first;
  String level = levels.first;
  String trainingMode = trainingModes.first;

  double days = 4;

  static const int totalSteps = 4;

  @override
  void dispose() {
    name.dispose();
    weight.dispose();
    super.dispose();
  }

  // ============================================================
  // FINISH ONBOARDING
  // ============================================================

  void finish() {
    if (name.text.trim().isEmpty) {
      _showMessage('Please enter your name.');
      setState(() {
        _forward = false;
        step = 0;
      });
      return;
    }

    final w = double.tryParse(weight.text.trim());

    if (w == null || w <= 0 || w > 500) {
      _showMessage('Please enter a valid body weight.');
      setState(() {
        _forward = false;
        step = 0;
      });
      return;
    }

    HapticFeedback.mediumImpact();

    ref.read(weightsProvider.notifier).add(w);

    ref.read(profileProvider.notifier).update(
          Profile(
            name: name.text.trim(),
            goal: goal,
            level: level,
            trainingMode: trainingMode,
            days: days.round(),
            weightKg: w,
            onboarded: true,
          ),
        );
  }

  void _showMessage(String message) {
    HapticFeedback.lightImpact();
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

  // ============================================================
  // NAVIGATION
  // ============================================================

  void nextStep() {
    if (step == 0) {
      if (name.text.trim().isEmpty) {
        _showMessage('Please enter your name.');
        return;
      }

      final w = double.tryParse(weight.text.trim());

      if (w == null || w <= 0 || w > 500) {
        _showMessage('Please enter a valid body weight.');
        return;
      }
    }

    if (step < totalSteps - 1) {
      HapticFeedback.selectionClick();
      FocusScope.of(context).unfocus();
      setState(() {
        _forward = true;
        step++;
      });
    } else {
      finish();
    }
  }

  void previousStep() {
    if (step > 0) {
      HapticFeedback.selectionClick();
      FocusScope.of(context).unfocus();
      setState(() {
        _forward = false;
        step--;
      });
    }
  }

  // Staggered entrance helper for page content.
  Widget _r(int index, Widget child) {
    return _Reveal(
      delay: Duration(milliseconds: 90 + 70 * index),
      child: child,
    );
  }

  // ============================================================
  // REUSABLE OPTION CHIPS
  // ============================================================

  Widget chips(
    List<String> options,
    String selected,
    void Function(String) onSelected,
  ) {
    return Wrap(
      spacing: 9,
      runSpacing: 12,
      children: [
        for (var i = 0; i < options.length; i++)
          _OptionPill(
            label: options[i],
            color: _accent(i),
            tilt: i.isEven ? -0.012 : 0.012,
            selected: selected == options[i],
            onTap: () {
              if (selected == options[i]) return;
              HapticFeedback.selectionClick();
              setState(() => onSelected(options[i]));
            },
          ),
      ],
    );
  }

  // ============================================================
  // STEP 1 — WELCOME AND PERSONAL DETAILS
  // ============================================================

  Widget welcomePage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        _r(
          0,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _Highlight(
                      'EVOLVE',
                      color: _P.yellow,
                      size: 46,
                      delay: Duration(milliseconds: 350),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'YOUR FITNESS. YOUR EVOLUTION.',
                      style: _caps(10, color: _P.red, spacing: 2.2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const _StampDrop(letter: 'E'),
            ],
          ),
        ),
        const SizedBox(height: 34),
        _r(
          2,
          Text(
            'Let\'s get to know you.',
            style: _serif(29, weight: FontWeight.w700, height: 1.1),
          ),
        ),
        const SizedBox(height: 6),
        _r(2, const _Scribble(width: 110, color: _P.blue)),
        const SizedBox(height: 12),
        _r(
          3,
          Text(
            'Tell us a little about yourself to personalize your fitness journey.',
            style: _serif(15,
                style: FontStyle.italic, color: _P.inkSoft, height: 1.5),
          ),
        ),
        const SizedBox(height: 26),
        _r(4, const _H('What should we call you?', color: _P.red)),
        _r(
          5,
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            cursorColor: _P.blue,
            style: _body(15, color: _P.ink, weight: FontWeight.w600),
            decoration: _inputDeco(
              'Enter your name',
              Icons.person_outline,
              accent: _P.red,
            ),
          ),
        ),
        _r(6, const _H('Current body weight', color: _P.teal)),
        _r(
          7,
          TextField(
            controller: weight,
            cursorColor: _P.blue,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            style: _body(15, color: _P.ink, weight: FontWeight.w600),
            decoration: _inputDeco(
              'Enter your weight',
              Icons.monitor_weight_outlined,
              accent: _P.teal,
              suffix: 'KG',
            ),
          ),
        ),
        const SizedBox(height: 24),
        _r(
          8,
          _Sheet(
            radius: 12,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _P.green.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child:
                      const Icon(Icons.lock_outline, color: _P.green, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Your fitness information stays part of your personal profile.',
                    style: _body(11.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // STEP 2 — TRAINING MODE
  // ============================================================

  Widget trainingModePage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        _r(
            0,
            const _H('Choose your training style',
                color: _P.purple, big: true)),
        _r(
          1,
          Text(
            'What kind of fitness journey do you want to follow?',
            style: _serif(15,
                style: FontStyle.italic, color: _P.inkSoft, height: 1.5),
          ),
        ),
        const SizedBox(height: 26),
        _r(
          2,
          _ModeCard(
            title: 'Balanced Fitness',
            subtitle: 'Build overall strength, improve endurance, '
                'mobility and general fitness.',
            icon: Icons.favorite_outline_rounded,
            color: _P.teal,
            tilt: -0.008,
            selected: trainingMode == 'Balanced Fitness',
            onTap: () => _pickMode('Balanced Fitness'),
          ),
        ),
        const SizedBox(height: 16),
        _r(
          3,
          _ModeCard(
            title: 'Bodybuilding & Muscle Growth',
            subtitle: 'Focus on muscle development, hypertrophy, '
                'training volume and strength progression.',
            icon: Icons.fitness_center_rounded,
            color: _P.red,
            tilt: 0.008,
            selected: trainingMode == 'Bodybuilding & Muscle Growth',
            onTap: () => _pickMode('Bodybuilding & Muscle Growth'),
          ),
        ),
        const SizedBox(height: 26),
        _r(
          4,
          _StickyNote(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Pulse(
                  child: Icon(
                    Icons.tips_and_updates_outlined,
                    color: _P.brown,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'You can combine both training styles '
                    'and change your preferences later.',
                    style: _serif(14,
                        style: FontStyle.italic, height: 1.45, color: _P.ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _pickMode(String value) {
    if (trainingMode == value) return;
    HapticFeedback.selectionClick();
    setState(() => trainingMode = value);
  }

  // ============================================================
  // STEP 3 — FITNESS GOAL
  // ============================================================

  Widget goalPage() {
    final goalIndex = math.max(0, goals.indexOf(goal));
    final goalColor = _accent(goalIndex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        _r(0, const _H('What is your main goal?', color: _P.orange, big: true)),
        _r(
          1,
          Text(
            'Choose what you want to achieve with EVOLVE.',
            style: _serif(15,
                style: FontStyle.italic, color: _P.inkSoft, height: 1.5),
          ),
        ),
        const SizedBox(height: 24),
        _r(2, chips(goals, goal, (value) => goal = value)),
        const SizedBox(height: 28),
        _r(
          3,
          _Sheet(
            tape: true,
            ruled: true,
            radius: 10,
            borderColor: goalColor.withValues(alpha: 0.7),
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: goalColor.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(color: goalColor.withValues(alpha: 0.7)),
                  ),
                  child: Icon(Icons.flag_outlined, color: goalColor, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('YOUR SELECTED GOAL',
                          style: _caps(9, color: goalColor, spacing: 2.2)),
                      const SizedBox(height: 6),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.4),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, if (current != null) current],
                        ),
                        child: Text(
                          goal,
                          key: ValueKey(goal),
                          style: _serif(20, weight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // STEP 4 — EXPERIENCE AND TRAINING DAYS
  // ============================================================

  Widget experiencePage() {
    final d = days.round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        _r(0, const _H('Your training experience', color: _P.blue, big: true)),
        _r(
          1,
          Text(
            'How experienced are you with fitness training?',
            style: _serif(15,
                style: FontStyle.italic, color: _P.inkSoft, height: 1.5),
          ),
        ),
        const SizedBox(height: 20),
        _r(2, chips(levels, level, (value) => level = value)),
        const SizedBox(height: 28),
        _r(3, const _H('How many days can you train?', color: _P.pink)),
        _r(
          4,
          Text(
            'Choose your preferred training frequency.',
            style: _serif(15,
                style: FontStyle.italic, color: _P.inkSoft, height: 1.5),
          ),
        ),
        const SizedBox(height: 18),
        _r(
          5,
          _Sheet(
            radius: 14,
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
            child: Column(
              children: [
                Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: CurvedAnimation(
                          parent: animation, curve: Curves.easeOutBack),
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: Text(
                      '$d',
                      key: ValueKey(d),
                      style: _serif(54,
                          weight: FontWeight.w700,
                          color: _accent(d),
                          height: 1),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: Text('DAYS PER WEEK', style: _caps(10, spacing: 2.4)),
                ),
                const SizedBox(height: 18),

                // Week bars that spring up in pen colours as the slider moves
                Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 380),
                                  curve: Curves.easeOutBack,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  height: i < d ? 34 : 12,
                                  decoration: BoxDecoration(
                                    color: i < d
                                        ? _accent(i)
                                        : _P.rule.withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: i < d
                                      ? ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: const CustomPaint(
                                            painter: _HatchPainter(),
                                            child: SizedBox.expand(),
                                          ),
                                        )
                                      : null,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _romans[i],
                                  style: _serif(
                                    10,
                                    style: FontStyle.italic,
                                    weight: FontWeight.w700,
                                    color: i < d ? _accent(i) : _P.inkSoft,
                                    height: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 5,
                    activeTrackColor: _accent(d),
                    inactiveTrackColor: _P.rule,
                    thumbColor: _accent(d),
                    overlayColor: _accent(d).withValues(alpha: 0.15),
                    activeTickMarkColor: Colors.white.withValues(alpha: 0.6),
                    inactiveTickMarkColor: _P.inkSoft.withValues(alpha: 0.4),
                    valueIndicatorColor: _P.ink,
                    valueIndicatorTextStyle:
                        _caps(11, color: _P.sheet, spacing: 0.6),
                  ),
                  child: Slider(
                    value: days,
                    min: 1,
                    max: 7,
                    divisions: 6,
                    label: '$d days',
                    onChanged: (value) {
                      if (value.round() != d) HapticFeedback.selectionClick();
                      setState(() => days = value);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('1 DAY', style: _caps(10, spacing: 1.4)),
                      Text('7 DAYS', style: _caps(10, spacing: 1.4)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        _r(
          6,
          _StickyNote(
            color: const Color(0xFFCFE6D0),
            child: Row(
              children: [
                Icon(Icons.calendar_month_outlined, color: _P.green, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    transitionBuilder: (child, animation) =>
                        FadeTransition(opacity: animation, child: child),
                    child: Text(
                      'You prefer training $d days per week.',
                      key: ValueKey(d),
                      style: _serif(15,
                          style: FontStyle.italic,
                          weight: FontWeight.w600,
                          color: _P.ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // PAGE CONTENT
  // ============================================================

  Widget get currentPage {
    switch (step) {
      case 0:
        return welcomePage();
      case 1:
        return trainingModePage();
      case 2:
        return goalPage();
      default:
        return experiencePage();
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final dir = _forward ? 1.0 : -1.0;
    final isLast = step == totalSteps - 1;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: _PaperBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              child: Column(
                children: [
                  // PROGRESS HEADER
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'EVOLVE',
                        style: _caps(15,
                            color: _P.red, spacing: 3, weight: FontWeight.w900),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: Offset(0, 0.5 * dir),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Text(
                          'STEP ${step + 1} OF $totalSteps',
                          key: ValueKey(step),
                          style: _caps(10, spacing: 1.4),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  _StepProgress(step: step, total: totalSteps),

                  const SizedBox(height: 22),

                  // PAGE CONTENT (slides left / right depending on direction)
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      clipBehavior: Clip.none,
                      padding: const EdgeInsets.only(bottom: 12),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 380),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topCenter,
                          fit: StackFit.passthrough,
                          children: [...previous, if (current != null) current],
                        ),
                        transitionBuilder: (child, animation) {
                          final incoming = child.key == ValueKey(step);
                          final begin = Offset(
                            (incoming ? 0.18 : -0.18) * dir,
                            0,
                          );
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: begin,
                                end: Offset.zero,
                              ).animate(animation),
                              child: ScaleTransition(
                                scale: Tween<double>(begin: 0.97, end: 1.0)
                                    .animate(animation),
                                child: child,
                              ),
                            ),
                          );
                        },
                        child: KeyedSubtree(
                          key: ValueKey(step),
                          child: currentPage,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // NAVIGATION BUTTONS
                  Row(
                    children: [
                      AnimatedSize(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.centerLeft,
                        child: step > 0
                            ? Row(
                                children: [
                                  _Pressable(
                                    onTap: previousStep,
                                    child: Container(
                                      height: 54,
                                      width: 54,
                                      decoration: BoxDecoration(
                                        color: _P.sheet,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: _P.ink.withValues(alpha: 0.65),
                                          width: 1.3,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.arrow_back_rounded,
                                        color: _P.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      Expanded(
                        child: _Pressable(
                          onTap: nextStep,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            height: 54,
                            decoration: BoxDecoration(
                              color: isLast ? _P.green : _P.red,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.3)),
                              boxShadow: const [
                                BoxShadow(
                                  color: _P.shadow,
                                  blurRadius: 10,
                                  offset: Offset(0, 5),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 250),
                                  transitionBuilder: (child, animation) =>
                                      FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: Tween<Offset>(
                                        begin: const Offset(0, 0.4),
                                        end: Offset.zero,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                                  child: Text(
                                    isLast ? 'START EVOLVING' : 'CONTINUE',
                                    key: ValueKey(isLast),
                                    style: _caps(13,
                                        color: Colors.white,
                                        spacing: 2.2,
                                        weight: FontWeight.w800),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const _NudgeArrow(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 6),

                  TextButton(
                    onPressed: () {
                      if (step == 0) {
                        _showMessage(
                          'Please complete your personal details first.',
                        );
                      } else {
                        nextStep();
                      }
                    },
                    child: Text(
                      'Continue setup',
                      style: _serif(13,
                          style: FontStyle.italic, color: _P.inkSoft),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// INPUT DECORATION
// ============================================================

InputDecoration _inputDeco(
  String hint,
  IconData icon, {
  required Color accent,
  String? suffix,
}) {
  OutlineInputBorder border(Color c, [double w = 1.1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: _body(14, color: _P.inkSoft.withValues(alpha: 0.7)),
    prefixIcon: Icon(icon, color: accent, size: 21),
    suffixText: suffix,
    suffixStyle: _caps(11, color: accent, spacing: 1.6),
    filled: true,
    fillColor: _P.sheet,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
    border: border(_P.rule),
    enabledBorder: border(_P.rule),
    focusedBorder: border(accent, 1.8),
  );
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
            const Positioned.fill(
              child: IgnorePointer(child: _Doodles()),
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

/// A few faint hand-drawn doodles that drift very slowly.
class _Doodles extends StatefulWidget {
  const _Doodles();

  @override
  State<_Doodles> createState() => _DoodlesState();
}

class _DoodlesState extends State<_Doodles>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _DoodlePainter(_c.value)),
      ),
    );
  }
}

class _DoodlePainter extends CustomPainter {
  final double t;

  const _DoodlePainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final a = t * 2 * math.pi;

    Paint pen(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = c.withValues(alpha: 0.22);

    // Circle top-right
    canvas.drawCircle(
      Offset(w * 0.86, h * 0.13 + math.sin(a) * 6),
      16,
      pen(_P.pink),
    );

    // Star bottom-left
    final star = Path();
    final sc = Offset(w * 0.1, h * 0.8 + math.cos(a) * 6);
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 11.0 : 4.5;
      final ang = -math.pi / 2 + i * math.pi / 5 + a * 0.15;
      final p = sc + Offset(math.cos(ang) * r, math.sin(ang) * r);
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    star.close();
    canvas.drawPath(star, pen(_P.orange));

    // Squiggle mid-right
    final sq = Path();
    final sx = w * 0.82;
    final sy = h * 0.58 + math.sin(a + 1) * 5;
    sq.moveTo(sx, sy);
    for (var i = 0; i < 4; i++) {
      sq.quadraticBezierTo(
          sx + i * 12 + 6, sy + (i.isEven ? -7 : 7), sx + i * 12 + 12, sy);
    }
    canvas.drawPath(sq, pen(_P.teal));

    // Cross bottom-right
    final cx = w * 0.9;
    final cy = h * 0.9 + math.cos(a + 2) * 5;
    canvas.drawLine(
        Offset(cx - 7, cy - 7), Offset(cx + 7, cy + 7), pen(_P.purple));
    canvas.drawLine(
        Offset(cx + 7, cy - 7), Offset(cx - 7, cy + 7), pen(_P.purple));
  }

  @override
  bool shouldRepaint(covariant _DoodlePainter old) => old.t != t;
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
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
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
  final Color color;

  const _Tape({required this.angle, this.color = _P.yellow});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 62,
        height: 20,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.78),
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

/// Yellow (or tinted) sticky note, slightly crooked, that pops in.
class _StickyNote extends StatelessWidget {
  final Widget child;
  final Color color;

  const _StickyNote({required this.child, this.color = _P.yellow});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.012,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [
            BoxShadow(color: _P.shadow, blurRadius: 10, offset: Offset(0, 5)),
          ],
        ),
        child: child,
      ),
    );
  }
}

/// Section heading with a coloured marker dot.
class _H extends StatelessWidget {
  final String text;
  final Color color;
  final bool big;

  const _H(this.text, {this.color = _P.red, this.big = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: big ? 6 : 20, bottom: big ? 8 : 10),
      child: big
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text,
                    style: _serif(29, weight: FontWeight.w700, height: 1.1)),
                const SizedBox(height: 6),
                _Scribble(width: 100, color: color),
              ],
            )
          : Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    text.toUpperCase(),
                    style: _caps(11, color: color, spacing: 1.8),
                  ),
                ),
              ],
            ),
    );
  }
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
    _timer = Timer(const Duration(milliseconds: 350), () {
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

/// Big serif word with a highlighter swatch that sweeps in behind it.
class _Highlight extends StatefulWidget {
  final String text;
  final Color color;
  final double size;
  final Duration delay;

  const _Highlight(
    this.text, {
    required this.color,
    required this.size,
    this.delay = Duration.zero,
  });

  @override
  State<_Highlight> createState() => _HighlightState();
}

class _HighlightState extends State<_Highlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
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
        final t = Curves.easeOutCubic.transform(_c.value);
        return Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 3,
              height: widget.size * 0.4,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: t,
                child: Container(
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
            child!,
          ],
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          widget.text,
          style: _serif(widget.size,
              weight: FontWeight.w800, height: 1.05, spacing: 2),
        ),
      ),
    );
  }
}

/// Round ink stamp that drops onto the page with a bounce and a tilt.
class _StampDrop extends StatefulWidget {
  final String letter;

  const _StampDrop({required this.letter});

  @override
  State<_StampDrop> createState() => _StampDropState();
}

class _StampDropState extends State<_StampDrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      _c.forward();
      Timer(const Duration(milliseconds: 360), () {
        if (mounted) HapticFeedback.lightImpact();
      });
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
        final scale = 2.2 - 1.2 * Curves.elasticOut.transform(t);
        final angle = -0.14 + (1 - Curves.easeOutCubic.transform(t)) * 0.5;
        return Opacity(
          opacity: Curves.easeOut.transform(math.min(1.0, t * 3)),
          child: Transform.rotate(
            angle: angle,
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
      child: SizedBox(
        width: 66,
        height: 66,
        child: CustomPaint(
          painter: const _StampRingPainter(),
          child: Center(
            child: Text(
              widget.letter,
              style: _serif(30,
                  style: FontStyle.italic,
                  weight: FontWeight.w700,
                  color: _P.red,
                  height: 1),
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

class _HatchPainter extends CustomPainter {
  const _HatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final hatch = Paint()
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.3);
    for (var y = size.height + size.width; y > 0; y -= 6) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - size.width), hatch);
    }
  }

  @override
  bool shouldRepaint(covariant _HatchPainter old) => false;
}

// ============================================================
// STEP PROGRESS — coloured marker segments
// ============================================================

class _StepProgress extends StatelessWidget {
  final int step;
  final int total;

  const _StepProgress({required this.step, required this.total});

  @override
  Widget build(BuildContext context) {
    const colors = [_P.red, _P.purple, _P.orange, _P.blue];

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < total; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == total - 1 ? 0 : 6),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: i <= step ? 1.0 : 0.0),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => Container(
                      height: 7,
                      decoration: BoxDecoration(
                        color: _P.rule.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: v,
                        child: Container(
                          decoration: BoxDecoration(
                            color: colors[i % colors.length],
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < total; i++)
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 300),
                    style: _serif(
                      13,
                      style: FontStyle.italic,
                      weight: i == step ? FontWeight.w800 : FontWeight.w500,
                      color: i <= step
                          ? colors[i % colors.length]
                          : _P.inkSoft.withValues(alpha: 0.6),
                    ),
                    child: Text(_romans[i]),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// ============================================================
// SELECTABLE CARDS
// ============================================================

/// Option pill that morphs between selected / unselected and
/// "stamps" a check mark when chosen.
class _OptionPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final double tilt;
  final VoidCallback onTap;

  const _OptionPill({
    required this.label,
    required this.selected,
    required this.color,
    required this.tilt,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedRotation(
        turns: (selected ? 0 : tilt) / (2 * math.pi),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutBack,
        child: AnimatedScale(
          scale: selected ? 1.05 : 1.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: selected
                  ? Color.alphaBlend(color.withValues(alpha: 0.16), _P.sheet)
                  : _P.sheet,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? color : _P.rule,
                width: selected ? 1.6 : 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: selected
                      ? color.withValues(alpha: 0.25)
                      : _P.shadow.withValues(alpha: 0.08),
                  blurRadius: selected ? 12 : 5,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  child: selected
                      ? Padding(
                          padding: const EdgeInsets.only(right: 7),
                          child: Icon(Icons.check_circle_rounded,
                              color: color, size: 16),
                        )
                      : const SizedBox.shrink(),
                ),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 280),
                  style: TextStyle(
                    color: selected ? color : _P.ink,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                  child: Text(label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final double tilt;
  final bool selected;
  final VoidCallback onTap;

  const _ModeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.tilt,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedRotation(
        turns: (selected ? 0 : tilt) / (2 * math.pi),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutBack,
        child: AnimatedScale(
          scale: selected ? 1.0 : 0.98,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutBack,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: selected
                      ? Color.alphaBlend(
                          color.withValues(alpha: 0.10), _P.sheet)
                      : _P.sheet,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? color : _P.rule,
                    width: selected ? 1.6 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:
                          selected ? color.withValues(alpha: 0.25) : _P.shadow,
                      blurRadius: selected ? 18 : 12,
                      offset: const Offset(0, 6),
                    ),
                    const BoxShadow(
                        color: Color(0xFFE3D8C1), offset: Offset(3, 4)),
                  ],
                ),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: selected ? 0.2 : 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color:
                                color.withValues(alpha: selected ? 0.8 : 0.3)),
                      ),
                      child: Icon(icon, color: color, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: _serif(17,
                                weight: FontWeight.w700, height: 1.2),
                          ),
                          const SizedBox(height: 5),
                          Text(subtitle, style: _body(11.5, height: 1.45)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: CurvedAnimation(
                            parent: animation, curve: Curves.easeOutBack),
                        child: child,
                      ),
                      child: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_off,
                        key: ValueKey(selected),
                        color: selected ? color : _P.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              // Tape pops onto the selected card
              Positioned(
                top: -9,
                right: 30,
                child: AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutBack,
                  child: _Tape(angle: 0.07, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// ANIMATED WIDGETS
// ============================================================

/// Fades and slides its child in after [delay].
class _Reveal extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final Duration duration;
  final double dy;

  const _Reveal({
    required this.child,
    this.delay = Duration.zero,
    this.duration =
        const Duration(milliseconds: 500), // ignore: unused_element_parameter
    this.dy = 22, // ignore: unused_element_parameter
  });

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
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
            child: child,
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
      scale: Tween<double>(begin: 1.0, end: 1.18).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: widget.child,
    );
  }
}

/// Little arrow that nudges forward on a loop.
class _NudgeArrow extends StatefulWidget {
  const _NudgeArrow();

  @override
  State<_NudgeArrow> createState() => _NudgeArrowState();
}

class _NudgeArrowState extends State<_NudgeArrow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.translate(
        offset: Offset(Curves.easeInOut.transform(_c.value) * 4, 0),
        child: child,
      ),
      child: const Icon(Icons.arrow_forward_rounded,
          color: Colors.white, size: 18),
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
        scale: _down ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
