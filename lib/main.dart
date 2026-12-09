import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'back4app_config.dart';
import 'core/auth.dart';
import 'core/cloud_sync.dart';
import 'core/data.dart';
import 'core/theme.dart';
import 'screens/auth_screen.dart';
import 'screens/onboarding.dart';
import 'screens/home.dart';
import 'screens/workouts.dart';
import 'screens/exercises.dart';
import 'screens/progress.dart';
import 'screens/profile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Connect to Back4App. Fall back to guest mode when local development
  // config or release dart-defines are missing, or initialization fails.
  final backendReady = await initBackend();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    ),
  );
  runApp(
    ProviderScope(
      overrides: [backendReadyProvider.overrideWithValue(backendReady)],
      child: const EvolveApp(),
    ),
  );
}

/// Paper palette used by the shell (matches the paper Home screen).
class _Paper {
  static const paper = Color(0xFFF4EDE0);
  static const sheet = Color(0xFFFBF7EE);
  static const ink = Color(0xFF2B2A28);
  static const inkSoft = Color(0xFF5F5A50);
  static const rule = Color(0xFFD3C7B0);
  static const red = Color(0xFFB3402F);
  static const yellow = Color(0xFFF3DB7C);
  static const shadow = Color(0x243B2F1A);
}

/// Smooth, bouncy scrolling everywhere + no ugly glow/stretch artifacts.
class _EvolveScrollBehavior extends MaterialScrollBehavior {
  const _EvolveScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
}

class EvolveApp extends ConsumerWidget {
  const EvolveApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final auth = authState.status;
    final cloudSync = ref.watch(cloudSyncProvider);
    final onboarded = ref.watch(
      profileProvider.select((profile) => profile.onboarded),
    );

    // Gate: splash -> sign in / register -> onboarding -> app.
    final Widget screen = switch (auth) {
      AuthStatus.loading => const _Splash(key: ValueKey('splash')),
      AuthStatus.signedOut => const AuthScreen(key: ValueKey('auth')),
      AuthStatus.signedIn => !authState.dataLoaded || cloudSync.isLoading
          ? const _Splash(key: ValueKey('splash'))
          : onboarded
              ? const Shell(key: ValueKey('shell'))
              : const OnboardingScreen(key: ValueKey('onboarding')),
      AuthStatus.guest => onboarded
          ? const Shell(key: ValueKey('shell'))
          : const OnboardingScreen(key: ValueKey('onboarding')),
    };

    return MaterialApp(
      title: 'EVOLVE',
      debugShowCheckedModeBanner: false,
      theme: evolveTheme(),
      scrollBehavior: const _EvolveScrollBehavior(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 650),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        child: screen,
      ),
    );
  }
}

/// Shown for a moment while the saved session is being restored.
class _Splash extends StatelessWidget {
  const _Splash({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: _Paper.paper,
      body: Center(
        child: Text(
          'EVOLVE',
          style: TextStyle(
            fontFamily: 'serif',
            fontFamilyFallback: ['Georgia', 'Noto Serif', 'serif'],
            fontSize: 26,
            fontWeight: FontWeight.w700,
            letterSpacing: 7,
            color: _Paper.ink,
          ),
        ),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  int selectedIndex = 0;

  late final AnimationController _pageController;
  late final Animation<double> _pageAnimation;

  // Screens stay alive inside IndexedStack, so scroll positions and
  // state are preserved when switching tabs.
  static const List<Widget> _screens = [
    HomeScreen(),
    WorkoutsScreen(),
    ExercisesScreen(),
    ProgressScreen(),
    ProfileScreen(),
  ];

  static const List<_NavItem> _items = [
    _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _NavItem(
      Icons.fitness_center_outlined,
      Icons.fitness_center_rounded,
      'Workouts',
    ),
    _NavItem(
      Icons.menu_book_outlined,
      Icons.menu_book_rounded,
      'Exercises',
    ),
    _NavItem(
      Icons.show_chart_rounded,
      Icons.stacked_line_chart_rounded,
      'Progress',
    ),
    _NavItem(
      Icons.person_outline_rounded,
      Icons.person_rounded,
      'Profile',
    ),
  ];

  /// Tabs that have already been restyled to the paper look.
  /// Add an index here as you convert each screen
  /// (e.g. {0, 1} once Workouts is paper too).
  static const Set<int> _paperTabs = {0};

  bool get _isPaperTab => _paperTabs.contains(selectedIndex);

  @override
  void initState() {
    super.initState();
    _pageController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 1,
    );
    _pageAnimation = CurvedAnimation(
      parent: _pageController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onTap(int index) {
    if (index == selectedIndex) return;
    HapticFeedback.selectionClick();
    setState(() => selectedIndex = index);
    _pageController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final paper = _isPaperTab;
    // Dark icons on paper tabs, light icons on the still-dark tabs.
    final iconBrightness = paper ? Brightness.dark : Brightness.light;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: paper ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: iconBrightness,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        // Paper behind paper tabs; theme default behind the others.
        backgroundColor: paper ? _Paper.paper : null,
        body: SafeArea(
          bottom: false,
          child: AnimatedBuilder(
            animation: _pageAnimation,
            builder: (context, child) {
              final t = _pageAnimation.value;
              return Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, (1 - t) * 18),
                  child: child,
                ),
              );
            },
            child: IndexedStack(
              index: selectedIndex,
              children: _screens,
            ),
          ),
        ),
        bottomNavigationBar: _EvolveNavBar(
          items: _items,
          selectedIndex: selectedIndex,
          onTap: _onTap,
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _NavItem(this.icon, this.selectedIcon, this.label);
}

/// Paper nav bar: a sheet of paper with a stacked-page edge and a
/// yellow highlighter-pill that slides under the selected tab.
class _EvolveNavBar extends StatelessWidget {
  final List<_NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const _EvolveNavBar({
    required this.items,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final count = items.length;
    // Maps index 0..n-1 to alignment -1..1
    final alignX =
        count == 1 ? 0.0 : -1.0 + (2.0 * selectedIndex / (count - 1));

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Container(
          height: 70,
          decoration: BoxDecoration(
            color: _Paper.sheet,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _Paper.rule),
            boxShadow: const [
              BoxShadow(
                color: _Paper.shadow,
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
              BoxShadow(
                color: Color(0xFFE3D8C1),
                offset: Offset(3, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(
              children: [
                // Sliding highlighter pill
                Positioned.fill(
                  child: AnimatedAlign(
                    alignment: Alignment(alignX, -0.62),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutBack,
                    child: FractionallySizedBox(
                      widthFactor: 1 / count,
                      child: Center(
                        child: Container(
                          width: 58,
                          height: 32,
                          decoration: BoxDecoration(
                            color: _Paper.yellow.withAlpha(190),
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Items
                Row(
                  children: List.generate(count, (i) {
                    return Expanded(
                      child: _NavButton(
                        item: items[i],
                        selected: i == selectedIndex,
                        onTap: () => onTap(i),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 9, bottom: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 32,
                child: Center(
                  child: AnimatedScale(
                    scale: selected ? 1.15 : 1.0,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutBack,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: animation,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: Icon(
                        selected ? item.selectedIcon : item.icon,
                        key: ValueKey(selected),
                        size: 24,
                        color: selected ? _Paper.red : _Paper.inkSoft,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: selected ? 0.4 : 0.1,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? _Paper.ink : _Paper.inkSoft,
                ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
