import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ============================================================
// EVOLVE COLOR SYSTEM
// ============================================================

class C {
  C._();

  static const obsidian = Color(0xFF09090B);
  static const crimson = Color(0xFFE51D42);
  static const crimsonDark = Color(0xFFB81232);

  static const porcelain = Color(0xFFF4F4F5);
  static const graphite = Color(0xFF222228);
  static const surface = Color(0xFF151519);
  static const muted = Color(0xFF92929B);

  static const green = Color(0xFF35C98B);
  static const amber = Color(0xFFFFB547);
  static const border = Color(0xFF292930);

  static const white = Colors.white;
}

// ============================================================
// EVOLVE MOTION + EFFECT TOKENS
// Shared timings, curves and glows so every animation in the app
// feels like it belongs to the same system.
// ============================================================

class Motion {
  Motion._();

  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 300);
  static const slow = Duration(milliseconds: 600);

  /// Smooth deceleration - default for most movement.
  static const Curve smooth = Curves.easeOutCubic;

  /// Slight overshoot - for pops, selections and emphasis.
  static const Curve bounce = Curves.easeOutBack;
}

class Ev {
  Ev._();

  /// Soft crimson glow used for selected / highlighted elements.
  static List<BoxShadow> glow([double alpha = 0.25, double blur = 18]) => [
        BoxShadow(
          color: C.crimson.withValues(alpha: alpha),
          blurRadius: blur,
          offset: const Offset(0, 6),
        ),
      ];

  static const LinearGradient crimsonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [C.crimson, C.crimsonDark],
  );
}

// ============================================================
// EVOLVE TYPOGRAPHY
// ============================================================

class EvText {
  EvText._();

  static TextStyle get heading => GoogleFonts.inter(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: C.porcelain,
        letterSpacing: -0.8,
      );

  static TextStyle get title => GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: C.porcelain,
      );

  static TextStyle get body => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: C.porcelain,
      );

  static TextStyle get caption => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: C.muted,
      );

  static TextStyle get overline => GoogleFonts.inter(
        fontSize: 10,
        fontWeight: FontWeight.w800,
        color: C.muted,
        letterSpacing: 1.4,
      );
}

// ============================================================
// NUMBER STYLE
// ============================================================

const numStyle = TextStyle(
  fontWeight: FontWeight.w800,
  fontFeatures: [FontFeature.tabularFigures()],
);

// ============================================================
// EVOLVE APPLICATION THEME
// ============================================================

ThemeData evolveTheme() {
  final base = ThemeData.dark(useMaterial3: true);

  return base.copyWith(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: C.obsidian,
    splashFactory: InkRipple.splashFactory,
    splashColor: C.crimson.withValues(alpha: 0.10),
    highlightColor: C.crimson.withValues(alpha: 0.05),

    colorScheme: const ColorScheme.dark(
      primary: C.crimson,
      onPrimary: Colors.white,
      secondary: C.crimson,
      surface: C.surface,
      onSurface: C.porcelain,
      error: Color(0xFFFF5252),
    ),

    textTheme: GoogleFonts.interTextTheme(
      base.textTheme,
    ).apply(
      bodyColor: C.porcelain,
      displayColor: C.porcelain,
    ),

    // PAGE TRANSITIONS (smooth slide + swipe-back on both platforms)
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),

    // APP BAR
    appBarTheme: const AppBarTheme(
      backgroundColor: C.obsidian,
      foregroundColor: C.porcelain,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),

    // CARD
    cardTheme: CardThemeData(
      color: C.graphite,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: C.border),
      ),
    ),

    // NAVIGATION BAR (kept for fallback; the app uses a custom bar)
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.obsidian,
      indicatorColor: C.crimson.withValues(alpha: 0.16),
      elevation: 0,
      height: 68,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const IconThemeData(color: C.crimson, size: 23);
        }

        return const IconThemeData(color: C.muted, size: 22);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        return TextStyle(
          color: states.contains(WidgetState.selected) ? C.crimson : C.muted,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        );
      }),
    ),

    // INPUT FIELDS
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.graphite,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 16,
      ),
      hintStyle: const TextStyle(color: C.muted, fontSize: 13),
      labelStyle: const TextStyle(color: C.muted, fontSize: 13),
      // Icons light up crimson while the field is focused.
      prefixIconColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.focused) ? C.crimson : C.muted,
      ),
      suffixIconColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.focused) ? C.crimson : C.muted,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.crimson, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    ),

    // TEXT SELECTION / CURSOR
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: C.crimson,
      selectionColor: C.crimson.withValues(alpha: 0.30),
      selectionHandleColor: C.crimson,
    ),

    // PRIMARY BUTTON
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.crimson,
        foregroundColor: Colors.white,
        disabledBackgroundColor: C.graphite,
        disabledForegroundColor: C.muted,
        minimumSize: const Size.fromHeight(52),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),

    // OUTLINED BUTTON
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.porcelain,
        side: const BorderSide(color: C.border),
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    ),

    // TEXT BUTTON
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: C.crimson,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),

    // CHOICE CHIP
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: C.graphite,
      selectedColor: C.crimson,
      disabledColor: C.surface,
      labelStyle: const TextStyle(
        color: C.porcelain,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      side: const BorderSide(color: C.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),

    // SLIDER
    sliderTheme: SliderThemeData(
      activeTrackColor: C.crimson,
      inactiveTrackColor: C.border,
      thumbColor: C.crimson,
      trackHeight: 5,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
      overlayColor: C.crimson.withValues(alpha: 0.12),
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
      valueIndicatorColor: C.crimson,
      valueIndicatorTextStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
      ),
    ),

    // SWITCH / CHECKBOX / RADIO
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? C.crimson : C.graphite,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? C.crimson : C.graphite,
      ),
      checkColor: WidgetStateProperty.all(Colors.white),
      side: const BorderSide(color: C.border, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? C.crimson : C.muted,
      ),
    ),

    // SCROLLBAR
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.all(C.crimson.withValues(alpha: 0.45)),
      thickness: WidgetStateProperty.all(3),
      radius: const Radius.circular(8),
    ),

    // TOOLTIP
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: C.graphite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: C.border),
      ),
      textStyle: const TextStyle(
        color: C.porcelain,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),

    // DIVIDERS
    dividerTheme: const DividerThemeData(
      color: C.border,
      thickness: 1,
      space: 24,
    ),

    // ICONS
    iconTheme: const IconThemeData(color: C.porcelain, size: 22),

    // DIALOG
    dialogTheme: DialogThemeData(
      backgroundColor: C.graphite,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      titleTextStyle: const TextStyle(
        color: C.porcelain,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
      contentTextStyle: const TextStyle(
        color: C.porcelain,
        fontSize: 14,
      ),
    ),

    // BOTTOM SHEET
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.graphite,
      modalBackgroundColor: C.graphite,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),

    // SNACKBAR
    snackBarTheme: SnackBarThemeData(
      backgroundColor: C.graphite,
      contentTextStyle: const TextStyle(
        color: C.porcelain,
        fontSize: 13,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
    ),

    // PROGRESS INDICATOR
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: C.crimson,
      linearTrackColor: C.border,
    ),
  );
}

// ============================================================
// REUSABLE EVOLVE CARD
// - same API as before (child / onTap / padding / color)
// - tappable cards now press down slightly and ripple in crimson
// - color changes animate smoothly (e.g. selected state)
// ============================================================

class EvCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? color;

  const EvCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.color,
  });

  @override
  State<EvCard> createState() => _EvCardState();
}

class _EvCardState extends State<EvCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    final tappable = widget.onTap != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedScale(
        scale: _down && tappable ? 0.98 : 1.0,
        duration: Motion.fast,
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: Motion.normal,
          curve: Motion.smooth,
          width: double.infinity,
          decoration: BoxDecoration(
            color: widget.color ?? C.graphite,
            borderRadius: radius,
            border: Border.all(color: C.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged:
                  tappable ? (value) => setState(() => _down = value) : null,
              borderRadius: radius,
              splashColor: C.crimson.withValues(alpha: 0.10),
              highlightColor: C.crimson.withValues(alpha: 0.05),
              child: Padding(
                padding: widget.padding,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// REUSABLE STATISTIC WIDGET
// Numeric values (e.g. "12", "72.5 kg", "3.4K") count up smoothly
// the first time they appear and whenever they change.
// Anything else (e.g. "1,200", "--") is shown as plain text.
// ============================================================

class Stat extends StatelessWidget {
  final String value;
  final String label;
  final IconData? icon;
  final Color color;
  final bool animate;

  const Stat(
    this.value,
    this.label, {
    super.key,
    this.icon,
    this.color = C.crimson,
    this.animate = true,
  });

  static final RegExp _numeric = RegExp(r'^(\d+(?:\.\d+)?)(\D*)$');

  Widget _valueText() {
    final style = numStyle.copyWith(fontSize: 24, color: C.porcelain);
    final match = animate ? _numeric.firstMatch(value) : null;

    if (match == null) return Text(value, style: style);

    final target = double.parse(match.group(1)!);
    final suffix = match.group(2)!;
    final dot = match.group(1)!.indexOf('.');
    final decimals = dot == -1 ? 0 : match.group(1)!.length - dot - 1;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: const Duration(milliseconds: 900),
      curve: Motion.smooth,
      builder: (_, v, __) => Text(
        '${v.toStringAsFixed(decimals)}$suffix',
        style: style,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
        ],
        _valueText(),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(color: C.muted, fontSize: 12),
        ),
      ],
    );
  }
}

// ============================================================
// REUSABLE SECTION HEADING
// Now with a small crimson accent bar that grows in.
// ============================================================

class H extends StatelessWidget {
  final String text;
  final String? subtitle;
  final Widget? trailing;

  const H(
    this.text, {
    super.key,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 500),
            curve: Motion.bounce,
            builder: (_, t, __) => Container(
              width: 3.5,
              height: 20 * t.clamp(0.0, 1.2),
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                color: C.crimson,
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: C.crimson.withValues(alpha: 0.4),
                    blurRadius: 8,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: C.porcelain,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: const TextStyle(color: C.muted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
