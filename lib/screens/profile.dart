import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth.dart';
import '../core/data.dart';

// ============================================================
// EVOLVE — PROFILE  ·  "FIELD NOTES"  (paper edition)
//
// Same logic as before — only the visual layer changed:
// warm paper, ink, tape, stamps, pencil shading.
//
// Self-contained styling. It no longer needs core/theme.dart.
// It still needs:
//   core/data.dart → profileProvider, trainingModes, goals, levels, fmtKg()
//
// Public API unchanged: ProfileScreen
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

const _romans = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];
String _roman(int i) => i < _romans.length ? _romans[i] : '${i + 1}';

// ============================================================
// SCREEN
// ============================================================

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final notifier = ref.read(profileProvider.notifier);
    final auth = ref.watch(authProvider);

    // Staggered entrance: each section fades + slides in after the previous.
    var order = 0;
    Widget reveal(Widget child) {
      final step = order < 10 ? order : 10;
      order++;
      return _Reveal(
        delay: Duration(milliseconds: 70 * step),
        child: child,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Material(
        type: MaterialType.transparency,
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
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    // ======================================================
                    // HEADER
                    // ======================================================
                    reveal(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('FIELD NOTES  ·  PROFILE',
                              style: _caps(10, color: _P.red, spacing: 2.8)),
                          const SizedBox(height: 8),
                          Text('Your Profile',
                              style: _serif(44,
                                  height: 1.0, weight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          const _Scribble(),
                          const SizedBox(height: 12),
                          Text(
                            'Your fitness journey, your way.',
                            style: _serif(15,
                                style: FontStyle.italic, color: _P.inkSoft),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 26),

                    // ======================================================
                    // PROFILE OVERVIEW
                    // ======================================================
                    reveal(
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _Sheet(
                          ruled: true,
                          tape: true,
                          radius: 10,
                          padding: const EdgeInsets.fromLTRB(22, 28, 18, 22),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  _StampAvatar(
                                      initials: _initials(profile.name)),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          profile.name.isEmpty
                                              ? 'Your Name'
                                              : profile.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: _serif(26,
                                              weight: FontWeight.w700,
                                              height: 1.1),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            const Icon(Icons.bolt_rounded,
                                                color: _P.blue, size: 14),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                profile.trainingMode,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: _body(12,
                                                    color: _P.inkSoft,
                                                    weight: FontWeight.w600),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Tooltip(
                                    message: 'Edit profile',
                                    child: _RoundBtn(
                                      icon: Icons.edit_outlined,
                                      size: 40,
                                      onTap: () => _editProfile(context),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 22),
                              const _DashedRule(),
                              const SizedBox(height: 20),
                              Row(
                                children: [
                                  Expanded(
                                    child: _ProfileStat(
                                      value: profile.age.toDouble(),
                                      label: 'Age',
                                      format: (v) => '${v.round()}',
                                    ),
                                  ),
                                  const _VDash(height: 40),
                                  Expanded(
                                    child: _ProfileStat(
                                      value: profile.weightKg.toDouble(),
                                      label: 'Weight',
                                      format: (v) => '${fmtKg(v)} kg',
                                    ),
                                  ),
                                  const _VDash(height: 40),
                                  Expanded(
                                    child: _ProfileStat(
                                      value: profile.days.toDouble(),
                                      label: 'Days / week',
                                      format: (v) => '${v.round()}',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 40),

                    // ======================================================
                    // TRAINING MODE
                    // ======================================================
                    reveal(
                      const _SectionHeader(
                        'Training mode',
                        eyebrow: 'CHOOSE YOUR FOCUS',
                      ),
                    ),

                    for (final mode in trainingModes)
                      reveal(
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _SelectionCard(
                            title: mode,
                            subtitle: mode == 'Balanced Fitness'
                                ? 'Strength, endurance, mobility and overall fitness.'
                                : 'Muscle growth, progressive overload and strength.',
                            icon: mode == 'Balanced Fitness'
                                ? Icons.balance_rounded
                                : Icons.fitness_center_rounded,
                            selected: profile.trainingMode == mode,
                            onTap: () {
                              if (profile.trainingMode == mode) return;
                              HapticFeedback.selectionClick();
                              notifier
                                  .update(profile.copyWith(trainingMode: mode));
                            },
                          ),
                        ),
                      ),

                    const SizedBox(height: 28),

                    // ======================================================
                    // FITNESS GOAL
                    // ======================================================
                    reveal(
                      const _SectionHeader(
                        'Fitness goal',
                        eyebrow: 'WHAT ARE YOU WORKING TOWARD?',
                      ),
                    ),

                    reveal(
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final goal in goals)
                            _OptionPill(
                              label: goal,
                              selected: profile.goal == goal,
                              onTap: () {
                                if (profile.goal == goal) return;
                                HapticFeedback.selectionClick();
                                notifier.update(profile.copyWith(goal: goal));
                              },
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 40),

                    // ======================================================
                    // EXPERIENCE
                    // ======================================================
                    reveal(
                      const _SectionHeader(
                        'Experience level',
                        eyebrow: 'WHICH DESCRIBES YOU?',
                      ),
                    ),

                    reveal(
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final level in levels)
                            _OptionPill(
                              label: level,
                              selected: profile.level == level,
                              onTap: () {
                                if (profile.level == level) return;
                                HapticFeedback.selectionClick();
                                notifier.update(profile.copyWith(level: level));
                              },
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 40),

                    // ======================================================
                    // WEEKLY TRAINING DAYS
                    // ======================================================
                    reveal(
                      const _SectionHeader(
                        'Training days',
                        eyebrow: 'WEEKLY TARGET',
                      ),
                    ),

                    reveal(_WeeklyDaysSheet(
                      days: profile.days,
                      onChanged: (value) {
                        if (value == profile.days) return;
                        HapticFeedback.selectionClick();
                        notifier.update(profile.copyWith(days: value));
                      },
                    )),

                    const SizedBox(height: 40),

                    // ======================================================
                    // PROFILE INFORMATION
                    // ======================================================
                    reveal(
                      const _SectionHeader(
                        'About your profile',
                        eyebrow: 'AT A GLANCE',
                      ),
                    ),

                    reveal(
                      _Sheet(
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                        child: Column(
                          children: [
                            _InfoRow(
                              index: 0,
                              icon: Icons.flag_outlined,
                              label: 'Fitness goal',
                              value: profile.goal,
                            ),
                            const _DashedRule(alpha: 0.5),
                            _InfoRow(
                              index: 1,
                              icon: Icons.trending_up_rounded,
                              label: 'Experience',
                              value: profile.level,
                            ),
                            const _DashedRule(alpha: 0.5),
                            _InfoRow(
                              index: 2,
                              icon: Icons.calendar_today_outlined,
                              label: 'Training schedule',
                              value: '${profile.days} days per week',
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 40),

                    // ======================================================
                    // ACCOUNT
                    // ======================================================
                    reveal(
                      _SectionHeader(
                        'Account',
                        eyebrow: auth.status == AuthStatus.signedIn
                            ? 'SIGNED IN'
                            : 'GUEST MODE',
                      ),
                    ),

                    reveal(
                      _AccountSheet(
                        auth: auth,
                        onPressed: () =>
                            _confirmSignOut(context, ref, auth.status),
                      ),
                    ),

                    const SizedBox(height: 44),

                    // ======================================================
                    // APP IDENTITY
                    // ======================================================
                    reveal(const _Footer()),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));

    if (name.trim().isEmpty) return 'E';

    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }

    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _confirmSignOut(
    BuildContext context,
    WidgetRef ref,
    AuthStatus status,
  ) async {
    HapticFeedback.selectionClick();

    final confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Sign out',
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
      pageBuilder: (context, _, __) =>
          _SignOutDialog(guest: status == AuthStatus.guest),
    );

    if (confirmed != true) return;

    HapticFeedback.mediumImpact();
    // The app's root listens to authProvider and swaps to the sign-in screen.
    await ref.read(authProvider.notifier).signOut();
  }

  void _editProfile(BuildContext context) {
    HapticFeedback.selectionClick();
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Edit profile',
      barrierColor: const Color(0xAA2B2A28),
      transitionDuration: const Duration(milliseconds: 300),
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
      pageBuilder: (context, _, __) => const _EditProfileDialog(),
    );
  }
}

// ============================================================
// EDIT DIALOG
// (stateful so it owns and disposes its own controllers safely)
// ============================================================

class _EditProfileDialog extends ConsumerStatefulWidget {
  const _EditProfileDialog();

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  late final TextEditingController nameController;
  late final TextEditingController ageController;
  late final TextEditingController weightController;

  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(profileProvider);
    nameController = TextEditingController(text: profile.name);
    ageController = TextEditingController(text: profile.age.toString());
    weightController = TextEditingController(
      text: profile.weightKg.toString(),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    ageController.dispose();
    weightController.dispose();
    super.dispose();
  }

  void _save() {
    final profile = ref.read(profileProvider);
    final name = nameController.text.trim();
    final age = int.tryParse(ageController.text.trim());
    final weight = double.tryParse(weightController.text.trim());

    if (name.isEmpty ||
        age == null ||
        age < 1 ||
        age > 120 ||
        weight == null ||
        weight <= 0 ||
        weight > 500) {
      HapticFeedback.lightImpact();
      setState(() => _error = 'Please enter valid profile details.');
      return;
    }

    ref.read(profileProvider.notifier).update(
          profile.copyWith(
            name: name,
            age: age,
            weightKg: weight,
          ),
        );

    HapticFeedback.mediumImpact();

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Profile updated successfully.',
              style: _body(13, color: _P.sheet)),
          backgroundColor: _P.ink,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text.toUpperCase(), style: _caps(9, spacing: 2.2)),
      );

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.only(bottom: inset),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Material(
              color: Colors.transparent,
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: _P.ink),
                child: _Sheet(
                  ruled: true,
                  tape: true,
                  radius: 10,
                  padding: const EdgeInsets.fromLTRB(24, 30, 24, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('EDIT PROFILE',
                          style: _caps(10, color: _P.red, spacing: 2.8)),
                      const SizedBox(height: 6),
                      Text('Your details',
                          style:
                              _serif(28, height: 1.1, weight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      const _Scribble(),
                      const SizedBox(height: 20),
                      _label('Name'),
                      TextField(
                        controller: nameController,
                        textCapitalization: TextCapitalization.words,
                        cursorColor: _P.blue,
                        style: _body(14),
                        decoration: _inputDeco(
                            'Your name', Icons.person_outline_rounded),
                      ),
                      const SizedBox(height: 14),
                      _label('Age'),
                      TextField(
                        controller: ageController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        cursorColor: _P.blue,
                        style: _body(14),
                        decoration: _inputDeco('Years', Icons.cake_outlined),
                      ),
                      const SizedBox(height: 14),
                      _label('Body weight'),
                      TextField(
                        controller: weightController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        cursorColor: _P.blue,
                        style: _body(14),
                        decoration: _inputDeco(
                            'Kilograms', Icons.monitor_weight_outlined,
                            suffix: 'kg'),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topLeft,
                        child: _error == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Row(
                                  children: [
                                    const Icon(Icons.edit_note_rounded,
                                        color: _P.red, size: 16),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: _serif(13,
                                            style: FontStyle.italic,
                                            color: _P.red),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: _PaperButton(
                              label: 'Cancel',
                              ghost: true,
                              height: 48,
                              onPressed: () => Navigator.pop(context),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _PaperButton(
                              label: 'Save',
                              icon: Icons.check_rounded,
                              height: 48,
                              onPressed: _save,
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
        ),
      ),
    );
  }
}

// ============================================================
// ACCOUNT
// ============================================================

class _AccountSheet extends StatelessWidget {
  final AuthState auth;
  final VoidCallback onPressed;

  const _AccountSheet({required this.auth, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final guest = auth.status == AuthStatus.guest;

    final title = guest
        ? 'Guest'
        : (auth.displayName.isNotEmpty ? auth.displayName : 'Your account');
    final subtitle = guest
        ? 'Your data stays on this device.'
        : (auth.email.isEmpty ? 'Signed in' : auth.email);

    return _Sheet(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _P.blue.withValues(alpha: 0.6),
                    width: 1.2,
                  ),
                ),
                child: Icon(
                  guest
                      ? Icons.person_outline_rounded
                      : Icons.verified_user_outlined,
                  color: _P.blue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _serif(19, weight: FontWeight.w700, height: 1.15),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _body(12, color: _P.inkSoft),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const _DashedRule(alpha: 0.5),
          const SizedBox(height: 18),
          _PaperButton(
            label: guest ? 'Sign in or create account' : 'Sign out',
            icon: guest ? Icons.login_rounded : Icons.logout_rounded,
            ghost: true,
            height: 50,
            onPressed: onPressed,
          ),
        ],
      ),
    );
  }
}

class _SignOutDialog extends StatelessWidget {
  final bool guest;

  const _SignOutDialog({required this.guest});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Material(
            color: Colors.transparent,
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: _P.ink),
              child: _Sheet(
                ruled: true,
                tape: true,
                radius: 10,
                padding: const EdgeInsets.fromLTRB(24, 30, 24, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(guest ? 'LEAVE GUEST MODE' : 'SIGN OUT',
                        style: _caps(10, color: _P.red, spacing: 2.8)),
                    const SizedBox(height: 8),
                    Text(
                      guest ? 'Switch to an account?' : 'Close this journal?',
                      style: _serif(26, height: 1.15, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Your profile and workout history on this device will be '
                      'cleared. They are not synced to the cloud yet.',
                      style: _body(13, color: _P.inkSoft, height: 1.5),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: _PaperButton(
                            label: 'Stay',
                            ghost: true,
                            height: 48,
                            onPressed: () => Navigator.pop(context, false),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _PaperButton(
                            label: guest ? 'Continue' : 'Sign out',
                            height: 48,
                            onPressed: () => Navigator.pop(context, true),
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
      ),
    );
  }
}

// ============================================================
// PROFILE WIDGETS
// ============================================================

/// Monogram inside a rubber-stamp ring.
class _StampAvatar extends StatelessWidget {
  final String initials;

  const _StampAvatar({required this.initials});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.14,
      child: SizedBox(
        width: 68,
        height: 68,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: const _StampRingPainter(),
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text(
                  initials,
                  key: ValueKey(initials),
                  style: _serif(
                    initials.length > 1 ? 24 : 28,
                    style: FontStyle.italic,
                    weight: FontWeight.w700,
                    color: _P.red,
                    height: 1,
                  ),
                ),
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

/// Stat whose number smoothly animates whenever the value changes.
class _ProfileStat extends StatelessWidget {
  final double value;
  final String label;
  final String Function(double) format;

  const _ProfileStat({
    required this.value,
    required this.label,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(end: value),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => Text(
            format(v),
            style: _serif(22, weight: FontWeight.w700, height: 1),
          ),
        ),
        const SizedBox(height: 6),
        Text(label.toUpperCase(), style: _caps(8, spacing: 1.6)),
      ],
    );
  }
}

class _SelectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SelectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: _Sheet(
        radius: 12,
        onTap: onTap,
        ruled: selected,
        color: selected
            ? Color.alphaBlend(_P.red.withValues(alpha: 0.05), _P.sheet)
            : _P.sheet,
        borderColor: selected ? _P.red.withValues(alpha: 0.7) : null,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected
                    ? _P.red.withValues(alpha: 0.1)
                    : Colors.transparent,
                border: Border.all(
                  color: selected
                      ? _P.red.withValues(alpha: 0.7)
                      : _P.inkSoft.withValues(alpha: 0.45),
                  width: 1.2,
                ),
              ),
              child: Icon(
                icon,
                color: selected ? _P.red : _P.inkSoft,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: _serif(18, weight: FontWeight.w700, height: 1.15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: _body(12, color: _P.inkSoft, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: animation,
                child: child,
              ),
              child: selected
                  ? Container(
                      key: const ValueKey('on'),
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: _P.red,
                      ),
                      child: const Icon(Icons.check_rounded,
                          color: Colors.white, size: 16),
                    )
                  : Container(
                      key: const ValueKey('off'),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _P.inkSoft.withValues(alpha: 0.5),
                          width: 1.2,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Weekly target: pencil-shaded day bars plus a slider.
class _WeeklyDaysSheet extends StatelessWidget {
  final int days;
  final ValueChanged<int> onChanged;

  const _WeeklyDaysSheet({required this.days, required this.onChanged});

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Icon(Icons.calendar_month_rounded, color: _P.red, size: 18),
              const SizedBox(width: 9),
              Expanded(
                child: Text('WEEKLY TARGET', style: _caps(10, spacing: 2.4)),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: animation,
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: Text(
                  '$days ${days == 1 ? 'day' : 'days'}',
                  key: ValueKey(days),
                  style: _serif(24,
                      weight: FontWeight.w700, color: _P.blue, height: 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Week bars that fill up as the slider moves
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: 36,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutBack,
                            margin: const EdgeInsets.symmetric(horizontal: 5),
                            height: i < days ? 36 : 12,
                            decoration: BoxDecoration(
                              color: i < days ? _P.blue : Colors.transparent,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(5),
                                topRight: Radius.circular(5),
                                bottomLeft: Radius.circular(1),
                                bottomRight: Radius.circular(1),
                              ),
                              border: Border.all(
                                color: i < days
                                    ? _P.blue
                                    : _P.inkSoft.withValues(alpha: 0.4),
                                width: 1,
                              ),
                            ),
                            child: i < days
                                ? const ClipRRect(
                                    borderRadius: BorderRadius.only(
                                      topLeft: Radius.circular(4),
                                      topRight: Radius.circular(4),
                                    ),
                                    child: CustomPaint(
                                      painter: _HatchPainter(),
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _letters[i],
                        style: _caps(9,
                            spacing: 0.5,
                            color: i < days ? _P.ink : _P.inkSoft),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          const SizedBox(height: 10),

          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: _P.blue,
              inactiveTrackColor: _P.rule,
              thumbColor: _P.red,
              overlayColor: _P.red.withValues(alpha: 0.12),
              activeTickMarkColor: _P.sheet.withValues(alpha: 0.8),
              inactiveTickMarkColor: _P.ink.withValues(alpha: 0.3),
              valueIndicatorColor: _P.ink,
              valueIndicatorTextStyle: _caps(11,
                  color: _P.sheet, spacing: 0.6, weight: FontWeight.w800),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
            ),
            child: Slider(
              value: days.toDouble().clamp(1.0, 7.0).toDouble(),
              min: 1,
              max: 7,
              divisions: 6,
              label: '$days days',
              onChanged: (value) => onChanged(value.round()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('1 DAY', style: _caps(9, spacing: 1.6)),
                Text('7 DAYS', style: _caps(9, spacing: 1.6)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pencil hatching for filled bars.
class _HatchPainter extends CustomPainter {
  const _HatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final hatch = Paint()
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.25);
    for (var y = size.height; y > -size.width; y -= 6) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - size.width), hatch);
    }
  }

  @override
  bool shouldRepaint(covariant _HatchPainter old) => false;
}

class _InfoRow extends StatelessWidget {
  final int index;
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.index,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              _roman(index),
              style: _serif(14,
                  color: _P.red,
                  style: FontStyle.italic,
                  weight: FontWeight.w700),
            ),
          ),
          Icon(icon, color: _P.blue, size: 17),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label.toUpperCase(), style: _caps(9, spacing: 1.8)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: AnimatedSwitcher(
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
                alignment: Alignment.centerRight,
                children: [...previous, if (current != null) current],
              ),
              child: Text(
                value,
                key: ValueKey(value),
                textAlign: TextAlign.end,
                style: _serif(16, weight: FontWeight.w600, height: 1.2),
              ),
            ),
          ),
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
        const SizedBox(height: 18),
        Text('EVOLVE',
            style: _serif(20, weight: FontWeight.w700, spacing: 6, height: 1)),
        const SizedBox(height: 8),
        Text('BECOME MORE.',
            style:
                _caps(11, color: _P.ink, spacing: 5, weight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('EVOLVE  ·  FIELD NOTES', style: _caps(8, spacing: 3)),
      ],
    );
  }
}

// ============================================================
// SHARED PAPER PIECES
// ============================================================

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
          const _Scribble(),
        ],
      ),
    );
  }
}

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
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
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

class _VDash extends StatelessWidget {
  final double height;

  const _VDash({required this.height});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 1,
      height: height,
      child: const CustomPaint(painter: _VDashPainter()),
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

InputDecoration _inputDeco(String hint, IconData icon, {String? suffix}) {
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: _body(14, color: _P.inkSoft.withValues(alpha: 0.7)),
    prefixIcon: Icon(icon, color: _P.inkSoft, size: 20),
    suffixText: suffix,
    suffixStyle: _caps(11, color: _P.inkSoft, spacing: 1),
    filled: true,
    fillColor: _P.paper,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
    border: border(_P.rule),
    enabledBorder: border(_P.rule),
    focusedBorder: border(_P.blue, 1.6),
  );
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
            Text(
              label.toUpperCase(),
              style: _caps(12, color: fg, spacing: 2, weight: FontWeight.w800),
            ),
            if (icon != null) ...[
              const SizedBox(width: 8),
              Icon(icon, color: fg, size: 18),
            ],
          ],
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
// ANIMATED HELPERS
// ============================================================

/// Option pill that morphs between selected / unselected.
class _OptionPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _OptionPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedScale(
          scale: selected ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? _P.ink : _P.sheet,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected ? _P.ink : _P.inkSoft.withValues(alpha: 0.45),
              ),
              boxShadow: [
                BoxShadow(
                  color: selected ? _P.shadow : Colors.transparent,
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 280),
              style: TextStyle(
                color: selected ? _P.sheet : _P.inkSoft,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades and slides its child in after [delay].
class _Reveal extends StatefulWidget {
  final Widget child;
  final Duration delay;

  const _Reveal({required this.child, this.delay = Duration.zero});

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
    curve: Curves.easeOutCubic,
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
            offset: Offset(0, (1 - t) * 18),
            child: child,
          ),
        );
      },
    );
  }
}

/// Shrinks slightly while a finger is down on it.
class _Pressable extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;
  final double scale;

  const _Pressable({
    required this.onTap,
    required this.child,
    this.scale = 0.96,
  });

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
