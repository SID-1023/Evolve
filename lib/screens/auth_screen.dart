import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../back4app_config.dart';
import '../core/auth.dart';

// ============================================================
// EVOLVE — SIGN IN / CREATE ACCOUNT  ·  "FIELD NOTES"  (paper edition)
//
// One screen, two modes (Sign in / Create account), plus a
// "forgot password" sheet and a "continue without an account" path.
//
// Self-contained styling. It needs:
//   core/auth.dart         → authProvider, AuthN
//   back4app_config.dart   → backendReadyProvider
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

final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

// ============================================================
// SCREEN
// ============================================================

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  bool _register = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _setMode(bool register) {
    if (_register == register || _busy) return;
    HapticFeedback.selectionClick();
    setState(() {
      _register = register;
      _error = null;
      _formKey = GlobalKey<FormState>(); // drop old validation messages
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) {
      HapticFeedback.lightImpact();
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final auth = ref.read(authProvider.notifier);
    final error = _register
        ? await auth.register(
            name: _name.text,
            email: _email.text,
            password: _password.text,
          )
        : await auth.signIn(
            email: _email.text,
            password: _password.text,
          );

    // On success the root widget swaps this screen out, so it may be gone.
    if (!mounted) return;

    if (error == null) {
      HapticFeedback.mediumImpact();
      setState(() => _busy = false);
    } else {
      HapticFeedback.lightImpact();
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  void _openReset() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _P.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ResetSheet(initialEmail: _email.text.trim()),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text.toUpperCase(), style: _caps(9, spacing: 2.2)),
      );

  @override
  Widget build(BuildContext context) {
    final cloudReady = ref.watch(backendReadyProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: _PaperBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 36),
                  physics: const BouncingScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    _Reveal(delay: Duration.zero, child: _header()),
                    const SizedBox(height: 26),
                    _Reveal(
                      delay: const Duration(milliseconds: 90),
                      child: _tabs(),
                    ),
                    const SizedBox(height: 22),
                    if (!cloudReady) ...[
                      const _Reveal(
                        delay: Duration(milliseconds: 140),
                        child: _SetupNote(),
                      ),
                      const SizedBox(height: 22),
                    ],
                    _Reveal(
                      delay: const Duration(milliseconds: 180),
                      child: _formSheet(cloudReady),
                    ),
                    const SizedBox(height: 22),
                    _Reveal(
                      delay: const Duration(milliseconds: 260),
                      child: _guestLink(),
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

  // ---------------- Header ----------------

  Widget _header() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('EVOLVE  ·  FIELD NOTES',
                  style: _caps(10, color: _P.red, spacing: 2.8)),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: Text(
                  _register ? 'Begin your\njournal.' : 'Welcome\nback.',
                  key: ValueKey(_register),
                  style: _serif(44, height: 1.02, weight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 8),
              const _Scribble(),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: Text(
                  _register
                      ? 'One account keeps your progress with you.'
                      : 'Pick up where you left off.',
                  key: ValueKey('sub-$_register'),
                  style: _serif(15, style: FontStyle.italic, color: _P.inkSoft),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        const _StampMonogram(),
      ],
    );
  }

  // ---------------- Mode tabs ----------------

  Widget _tabs() {
    Widget tab(String label, bool register) {
      final selected = _register == register;
      return Semantics(
        button: true,
        selected: selected,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _setMode(register),
          child: Padding(
            padding: const EdgeInsets.only(right: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 220),
                  style: _caps(12,
                      color: selected ? _P.ink : _P.inkSoft, spacing: 2),
                  child: Text(label.toUpperCase()),
                ),
                const SizedBox(height: 7),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  height: 3,
                  width: selected ? 30 : 0,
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
    }

    return Row(children: [
      tab('Sign in', false),
      tab('Create account', true),
    ]);
  }

  // ---------------- Form ----------------

  Widget _formSheet(bool cloudReady) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _Sheet(
        ruled: true,
        tape: true,
        radius: 10,
        padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
        child: AutofillGroup(
          child: Form(
            key: _formKey,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_register) ...[
                    _label('Name'),
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      cursorColor: _P.blue,
                      style: _body(14),
                      decoration: _inputDeco(
                          'What should we call you?', Icons.person_outline),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Please enter your name.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                  _label('Email'),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    cursorColor: _P.blue,
                    style: _body(14),
                    decoration:
                        _inputDeco('you@example.com', Icons.mail_outline),
                    validator: (v) => _emailPattern.hasMatch((v ?? '').trim())
                        ? null
                        : 'Enter a valid email address.',
                  ),
                  const SizedBox(height: 16),
                  _label('Password'),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    textInputAction:
                        _register ? TextInputAction.next : TextInputAction.done,
                    autofillHints: [
                      _register
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    enableSuggestions: false,
                    autocorrect: false,
                    cursorColor: _P.blue,
                    style: _body(14),
                    onFieldSubmitted: (_) {
                      if (!_register) _submit();
                    },
                    decoration: _inputDeco(
                      _register ? 'At least 8 characters' : 'Your password',
                      Icons.lock_outline,
                      suffixIcon: IconButton(
                        tooltip: _obscure ? 'Show password' : 'Hide password',
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: _P.inkSoft,
                          size: 20,
                        ),
                      ),
                    ),
                    validator: (v) {
                      final value = v ?? '';
                      if (value.isEmpty) return 'Please enter your password.';
                      if (_register && value.length < 8) {
                        return 'Use at least 8 characters.';
                      }
                      return null;
                    },
                  ),
                  if (_register) ...[
                    const SizedBox(height: 16),
                    _label('Confirm password'),
                    TextFormField(
                      controller: _confirm,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.newPassword],
                      enableSuggestions: false,
                      autocorrect: false,
                      cursorColor: _P.blue,
                      style: _body(14),
                      onFieldSubmitted: (_) => _submit(),
                      decoration:
                          _inputDeco('Repeat password', Icons.lock_reset),
                      validator: (v) => v == _password.text
                          ? null
                          : 'Passwords do not match.',
                    ),
                  ],
                  if (!_register) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _busy ? null : _openReset,
                        style: TextButton.styleFrom(
                          foregroundColor: _P.blue,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text('Forgot password?',
                            style: _serif(13,
                                style: FontStyle.italic,
                                color: _P.blue,
                                weight: FontWeight.w600)),
                      ),
                    ),
                  ],
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topLeft,
                    child: _error == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 1),
                                  child: Icon(Icons.edit_note_rounded,
                                      color: _P.red, size: 17),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: _serif(13,
                                        style: FontStyle.italic,
                                        color: _P.red,
                                        height: 1.35),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 20),
                  _PaperButton(
                    label: _register ? 'Create account' : 'Sign in',
                    icon: Icons.arrow_forward_rounded,
                    loading: _busy,
                    onPressed: (_busy || !cloudReady) ? null : _submit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- Guest ----------------

  Widget _guestLink() {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 30),
          child: _DashedRule(),
        ),
        const SizedBox(height: 14),
        _Pressable(
          onTap: _busy
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  ref.read(authProvider.notifier).continueAsGuest();
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            child: Text(
              'Continue without an account',
              style: _serif(15,
                  style: FontStyle.italic,
                  color: _P.inkSoft,
                  weight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Your data stays on this device.',
          style: _caps(9, spacing: 1.6, weight: FontWeight.w600),
        ),
      ],
    );
  }
}

// ============================================================
// FORGOT PASSWORD SHEET
// ============================================================

class _ResetSheet extends ConsumerStatefulWidget {
  final String initialEmail;

  const _ResetSheet({required this.initialEmail});

  @override
  ConsumerState<_ResetSheet> createState() => _ResetSheetState();
}

class _ResetSheetState extends ConsumerState<_ResetSheet> {
  late final TextEditingController _email =
      TextEditingController(text: widget.initialEmail);

  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final email = _email.text.trim();

    if (!_emailPattern.hasMatch(email)) {
      HapticFeedback.lightImpact();
      setState(() => _error = 'Enter a valid email address.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    final error = await ref.read(authProvider.notifier).sendReset(email);
    if (!mounted) return;

    if (error == null) {
      HapticFeedback.mediumImpact();
      setState(() {
        _busy = false;
        _sent = true;
      });
    } else {
      HapticFeedback.lightImpact();
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle.merge(
      style: const TextStyle(color: _P.ink),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          14,
          22,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 3,
                decoration: BoxDecoration(
                  color: _P.ink.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('RESET PASSWORD',
                style: _caps(10, color: _P.red, spacing: 2.8)),
            const SizedBox(height: 6),
            Text('Lost your page?',
                style: _serif(30, height: 1.1, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            const _Scribble(),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _sent
                  ? Column(
                      key: const ValueKey('sent'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _StickyNote(
                          text:
                              'If an account exists for that address, a reset link is on its way. Check your inbox.',
                        ),
                        const SizedBox(height: 20),
                        _PaperButton(
                          label: 'Done',
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    )
                  : Column(
                      key: const ValueKey('form'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Enter your email and we will send you a link to choose a new one.',
                          style: _body(13, color: _P.inkSoft, height: 1.5),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          cursorColor: _P.blue,
                          style: _body(14),
                          onSubmitted: (_) => _send(),
                          decoration:
                              _inputDeco('you@example.com', Icons.mail_outline),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: _serif(13,
                                style: FontStyle.italic, color: _P.red),
                          ),
                        ],
                        const SizedBox(height: 20),
                        _PaperButton(
                          label: 'Send link',
                          icon: Icons.send_rounded,
                          loading: _busy,
                          onPressed: _busy ? null : _send,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// PIECES
// ============================================================

/// Shown when Back4App keys were not passed with --dart-define.
class _SetupNote extends StatelessWidget {
  const _SetupNote();

  @override
  Widget build(BuildContext context) {
    return _StickyNote(
      title: 'CLOUD LOGIN NOT SET UP',
      text: Back4AppConfig.isConfigured
          ? 'Could not connect to the server. You can still continue without an account.'
          : 'Run the app with --dart-define=BACK4APP_APP_ID and BACK4APP_CLIENT_KEY to enable accounts. You can still continue without one.',
    );
  }
}

class _StickyNote extends StatelessWidget {
  final String? title;
  final String text;

  const _StickyNote({this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.01,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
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
            if (title != null) ...[
              Text(title!, style: _caps(9, color: _P.brown, spacing: 2.4)),
              const SizedBox(height: 6),
            ],
            Text(
              text,
              style: _serif(14, style: FontStyle.italic, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _StampMonogram extends StatelessWidget {
  const _StampMonogram();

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
                'E',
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

InputDecoration _inputDeco(String hint, IconData icon, {Widget? suffixIcon}) {
  OutlineInputBorder border(Color c, [double w = 1.1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: _body(14, color: _P.inkSoft.withValues(alpha: 0.7)),
    prefixIcon: Icon(icon, color: _P.inkSoft, size: 20),
    suffixIcon: suffixIcon,
    errorStyle: _serif(12, style: FontStyle.italic, color: _P.red, height: 1.3),
    filled: true,
    fillColor: _P.sheet,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(vertical: 15, horizontal: 12),
    border: border(_P.rule),
    enabledBorder: border(_P.rule),
    focusedBorder: border(_P.blue, 1.7),
    errorBorder: border(_P.red.withValues(alpha: 0.8)),
    focusedErrorBorder: border(_P.red, 1.7),
  );
}

/// Primary (red stamp) button with an optional loading state.
class _PaperButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final double height;

  const _PaperButton({
    required this.label,
    this.icon,
    required this.onPressed,
    this.loading = false,
    this.height = 54,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = enabled || loading ? Colors.white : _P.inkSoft;
    final bg = enabled || loading ? _P.red : _P.rule.withValues(alpha: 0.7);

    return _Pressable(
      onTap: onPressed,
      scale: 0.97,
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          boxShadow: enabled || loading
              ? const [
                  BoxShadow(
                      color: _P.shadow, blurRadius: 8, offset: Offset(0, 4)),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: loading
              ? const SizedBox(
                  key: ValueKey('spin'),
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : Row(
                  key: const ValueKey('label'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label.toUpperCase(),
                      style: _caps(12,
                          color: fg, spacing: 2, weight: FontWeight.w800),
                    ),
                    if (icon != null) ...[
                      const SizedBox(width: 8),
                      Icon(icon, color: fg, size: 18),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

// ---------------- Paper basics ----------------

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

class _Sheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool ruled;
  final bool tape;

  const _Sheet({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 14,
    this.ruled = false,
    this.tape = false,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        color: _P.sheet,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _P.rule.withValues(alpha: 0.85)),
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

class _Reveal extends StatefulWidget {
  final Widget child;
  final Duration delay;

  const _Reveal({required this.child, required this.delay});

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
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
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}
