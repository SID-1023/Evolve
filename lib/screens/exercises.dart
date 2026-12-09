import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data.dart';
import '../core/exercise_gif.dart';

// ============================================================
// EVOLVE — EXERCISE LIBRARY  ·  "FIELD NOTES"  (paper edition)
//
// Same search, pagination, filtering, GIF handling and error states —
// only the visual layer changed: warm paper, ink, tape, stamps and
// pen colours (each muscle group gets its own colour).
//
// Self-contained styling. It no longer needs core/theme.dart.
// It still needs core/data.dart and core/exercise_gif.dart.
//
// Motion:
//   • Header stamp drops in, scribble underlines draw themselves
//   • Cards reveal in a stagger (first screenful, once per item)
//   • Filter pills pop and tint with their muscle colour
//   • Skeleton cards pulse, detail sheets reveal section by section
//   • Everything respects the system "reduce motion" setting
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

  static const accents = [red, blue, green, orange, purple, teal, pink];
}

/// Stable colour for any label (muscle, equipment ...).
Color _accentFor(String text) {
  var h = 0;
  for (final c in text.toLowerCase().codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _P.accents[h % _P.accents.length];
}

Color _levelColor(String level) {
  final l = level.toLowerCase();
  if (l.contains('begin')) return _P.green;
  if (l.contains('inter')) return _P.orange;
  if (l.contains('adv') || l.contains('expert')) return _P.red;
  return _P.blue;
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

class ExercisesScreen extends ConsumerStatefulWidget {
  const ExercisesScreen({super.key});

  @override
  ConsumerState<ExercisesScreen> createState() => _ExercisesState();
}

class _ExercisesState extends ConsumerState<ExercisesScreen> {
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();

  Timer? _searchDebounce;

  String q = '';
  String muscle = 'All';

  /// Online search starts from this many characters.
  static const int _minSearchLength = 2;

  /// Safety cap so a rare muscle filter can't auto-load the whole database.
  static const int _autoLoadCap = 300;

  /// Keep fetching pages until at least this many online matches are visible.
  static const int _minVisibleApi = 12;

  // Auto-load bookkeeping (never touched from build()).
  bool _autoLoadQueued = false;
  int _lastAutoLength = -1;
  bool _stalled = false;

  // Search self-healing: re-issue a stale-overwritten search once per query.
  String _healedFor = '';

  // Entrance animations play once per item, not on every scroll back.
  bool _headerShown = false;
  final Set<String> _revealed = <String>{};

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _scheduleAutoLoad();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ==========================================================
  // SEARCH
  // ==========================================================

  bool get _isSearching => q.length >= _minSearchLength;

  bool get _debouncing => _searchDebounce?.isActive ?? false;

  /// True when [value] (the catalog's searchQuery) is the text typed now.
  bool _sameQuery(Object? value) =>
      '$value'.trim().toLowerCase() == q.toLowerCase();

  void _onQueryChanged(String value) {
    final trimmed = value.trim();
    if (trimmed == q) return;

    setState(() => q = trimmed);
    _healedFor = '';

    final notifier = ref.read(apiExerciseCatalogProvider.notifier);

    _searchDebounce?.cancel();

    if (!_isSearching) {
      notifier.clearSearch();
      _scheduleAutoLoad();
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted || !_isSearching) return;
      ref.read(apiExerciseCatalogProvider.notifier).search(q);
    });
  }

  void _searchNow() {
    if (!_isSearching) return;
    _searchDebounce?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    ref.read(apiExerciseCatalogProvider.notifier).search(q);
    setState(() {});
  }

  void _clearQuery() {
    _searchDebounce?.cancel();
    _search.clear();
    setState(() => q = '');
    _healedFor = '';
    ref.read(apiExerciseCatalogProvider.notifier).clearSearch();
    _scheduleAutoLoad();
  }

  // ==========================================================
  // INFINITE SCROLL + AUTO LOAD (all outside build)
  // ==========================================================

  bool _canLoadMore(ApiExerciseCatalogState catalog) =>
      !catalog.isLoading &&
      !catalog.isLoadingMore &&
      catalog.hasNextPage &&
      catalog.error == null;

  void _onScroll() {
    if (_isSearching || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter >= 600) return;

    final catalog = ref.read(apiExerciseCatalogProvider);
    if (!_canLoadMore(catalog)) return;

    // With a muscle filter the list is short, so scrolling would otherwise
    // keep loading forever. The "Load more" button still works past the cap.
    if (muscle != 'All' && catalog.exercises.length >= _autoLoadCap) return;

    ref.read(apiExerciseCatalogProvider.notifier).loadNextPage();
  }

  void _resetAutoLoad() {
    _lastAutoLength = -1;
    _stalled = false;
  }

  void _scheduleAutoLoad() {
    if (_autoLoadQueued) return;
    _autoLoadQueued = true;

    scheduleMicrotask(() {
      _autoLoadQueued = false;
      if (mounted) _autoLoadIfNeeded();
    });
  }

  /// When filters leave only a few visible matches the list is too short to
  /// scroll, so keep fetching pages until there is something to see.
  void _autoLoadIfNeeded() {
    if (_isSearching) return;

    final catalog = ref.read(apiExerciseCatalogProvider);
    if (!_canLoadMore(catalog)) return;

    final loaded = catalog.exercises.length;
    if (loaded == 0 || loaded >= _autoLoadCap) return;
    if (_filterApi(catalog.exercises).length >= _minVisibleApi) return;

    // We already asked at this length and nothing new arrived: stop.
    if (loaded == _lastAutoLength) {
      if (!_stalled) setState(() => _stalled = true);
      return;
    }

    _lastAutoLength = loaded;
    ref.read(apiExerciseCatalogProvider.notifier).loadNextPage();
  }

  void _onCatalogChanged(
    ApiExerciseCatalogState? previous,
    ApiExerciseCatalogState next,
  ) {
    if (previous != null &&
        previous.exercises.length != next.exercises.length) {
      _stalled = false;
    }

    // A search just finished but its query is not the one typed now: a slow,
    // outdated response overwrote newer state. Ask again once.
    final wasSearching = previous?.isSearching ?? false;

    if (_isSearching &&
        wasSearching &&
        !next.isSearching &&
        !_debouncing &&
        next.searchError == null &&
        !_sameQuery(next.searchQuery) &&
        _healedFor != q) {
      _healedFor = q;
      scheduleMicrotask(() {
        if (mounted && _isSearching) {
          ref.read(apiExerciseCatalogProvider.notifier).search(q);
        }
      });
    }

    _scheduleAutoLoad();
  }

  // ==========================================================
  // DETAIL SHEETS
  // ==========================================================

  void _showSheet(Widget child) {
    HapticFeedback.selectionClick();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _P.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => child,
    );
  }

  void _openDetail(Exercise exercise) => _showSheet(_Detail(exercise));

  void _openApiDetail(ApiExercise exercise) =>
      _showSheet(_ApiDetail(exercise: exercise));

  // ==========================================================
  // FILTERING
  // ==========================================================

  List<ApiExercise> _filterApi(List<ApiExercise> source) {
    final query = q.toLowerCase();

    return source.where((exercise) {
      if (muscle != 'All') {
        final values = [...exercise.targetMuscles, ...exercise.bodyParts];
        if (!values.any((value) => _matchesMuscle(muscle, value))) {
          return false;
        }
      }

      // While searching, the server already matched the text.
      if (_isSearching || query.isEmpty) return true;

      return exercise.name.toLowerCase().contains(query) ||
          exercise.targetMuscles.any((v) => v.toLowerCase().contains(query)) ||
          exercise.secondaryMuscles
              .any((v) => v.toLowerCase().contains(query)) ||
          exercise.equipments.any((v) => v.toLowerCase().contains(query));
    }).toList();
  }

  /// ExerciseDB vocabulary. Target muscles: pectorals, lats, delts, quads,
  /// hamstrings, glutes, calves, abs, biceps, triceps, traps, spine, ...
  /// Body parts: back, cardio, chest, lower arms, lower legs, neck,
  /// shoulders, upper arms, upper legs, waist.
  bool _matchesMuscle(String selected, String value) {
    final v = value.toLowerCase();

    switch (selected) {
      case 'Chest':
        return v.contains('chest') || v.contains('pector');

      case 'Back':
        return v.contains('back') ||
            v.contains('lat') ||
            v.contains('trap') ||
            v.contains('spine') ||
            v.contains('erector') ||
            v.contains('rhomboid') ||
            v.contains('levator');

      case 'Shoulders':
        return v.contains('shoulder') ||
            v.contains('delt') ||
            v.contains('rotator');

      case 'Arms':
        return v.contains('bicep') ||
            v.contains('tricep') ||
            v.contains('forearm') ||
            v.contains('upper arm') ||
            v.contains('lower arm');

      case 'Legs':
        return v.contains('leg') ||
            v.contains('quad') ||
            v.contains('hamstring') ||
            v.contains('glute') ||
            v.contains('calve') ||
            v.contains('calf') ||
            v.contains('thigh') ||
            v.contains('adductor') ||
            v.contains('abductor');

      case 'Core':
        return v.contains('abs') ||
            v.contains('abdominal') ||
            v.contains('core') ||
            v.contains('oblique') ||
            v.contains('waist') ||
            v.contains('serratus');

      case 'Cardio':
        return v.contains('cardio');

      default:
        return v.contains(selected.toLowerCase());
    }
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(apiExerciseCatalogProvider);
    final notifier = ref.read(apiExerciseCatalogProvider.notifier);

    ref.listen<ApiExerciseCatalogState>(
      apiExerciseCatalogProvider,
      _onCatalogChanged,
    );

    final animateHeader = !_headerShown;
    _headerShown = true;

    final query = q.toLowerCase();

    // ---------------- LOCAL (BUILT-IN) EXERCISES ----------------
    final localExercises = exercises.where((exercise) {
      final matchesMuscle = muscle == 'All' || exercise.muscle == muscle;

      final matchesSearch = exercise.name.toLowerCase().contains(query) ||
          exercise.muscle.toLowerCase().contains(query) ||
          exercise.equipment.toLowerCase().contains(query);

      return matchesMuscle && matchesSearch;
    }).toList();

    // ---------------- ONLINE EXERCISES ----------------
    final source = _isSearching ? catalog.searchResults : catalog.exercises;
    final apiExercises = _filterApi(source);

    // Pending while a newer search is waiting or running, or when the data
    // on screen belongs to a different query than the one typed.
    final searchPending = _isSearching &&
        (_debouncing ||
            (catalog.searchError == null &&
                (catalog.isSearching || !_sameQuery(catalog.searchQuery))));

    final totalResults = localExercises.length + apiExercises.length;

    final autoLoadPossible = !_isSearching &&
        !_stalled &&
        catalog.hasNextPage &&
        catalog.error == null &&
        catalog.exercises.isNotEmpty &&
        catalog.exercises.length < _autoLoadCap;

    final waitingForMore =
        apiExercises.isEmpty && (catalog.isLoadingMore || autoLoadPossible);

    final capReached =
        muscle != 'All' && catalog.exercises.length >= _autoLoadCap;

    final filterItems = ['All', ...muscles];

    // ---------------- HEADER WIDGETS ----------------
    final header = <Widget>[
      _Reveal(
        animate: animateHeader,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('FIELD NOTES  ·  LIBRARY',
                      style: _caps(10, color: _P.red, spacing: 2.8)),
                  const SizedBox(height: 6),
                  Semantics(
                    header: true,
                    child: Text(
                      'Exercise Library',
                      style: _serif(34, weight: FontWeight.w700, height: 1.05),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const _Scribble(width: 110, color: _P.blue),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const _DumbbellStamp(),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _Reveal(
        animate: animateHeader,
        delay: const Duration(milliseconds: 60),
        child: Text(
          'Explore exercises and improve your technique.',
          style: _serif(15,
              style: FontStyle.italic, color: _P.inkSoft, height: 1.4),
        ),
      ),
      const SizedBox(height: 20),

      // Search
      _Reveal(
        animate: animateHeader,
        delay: const Duration(milliseconds: 120),
        child: TextField(
          controller: _search,
          onChanged: _onQueryChanged,
          onSubmitted: (_) => _searchNow(),
          textInputAction: TextInputAction.search,
          autocorrect: false,
          cursorColor: _P.blue,
          style: _body(15, color: _P.ink, weight: FontWeight.w600),
          decoration: _searchDecoration(
            suffix: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: animation,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: q.isNotEmpty
                  ? Semantics(
                      key: const ValueKey('clear'),
                      button: true,
                      label: 'Clear search',
                      excludeSemantics: true,
                      onTap: _clearQuery,
                      child: IconButton(
                        onPressed: _clearQuery,
                        tooltip: 'Clear search',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        icon:
                            const Icon(Icons.close_rounded, color: _P.inkSoft),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('empty')),
            ),
          ),
        ),
      ),

      const SizedBox(height: 22),

      // Muscle filters
      _Reveal(
        animate: animateHeader,
        delay: const Duration(milliseconds: 180),
        child: Semantics(
          header: true,
          child: Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: _P.orange,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 9),
              Text('TARGET MUSCLE',
                  style: _caps(11, color: _P.orange, spacing: 1.8)),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      _Reveal(
        animate: animateHeader,
        delay: const Duration(milliseconds: 230),
        child: SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < filterItems.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _FilterPill(
                    label: filterItems[i],
                    color: i == 0 ? _P.ink : _P.accents[i % _P.accents.length],
                    selected: muscle == filterItems[i],
                    onTap: () {
                      if (muscle == filterItems[i]) return;
                      HapticFeedback.selectionClick();
                      setState(() {
                        muscle = filterItems[i];
                        _resetAutoLoad();
                      });
                      _scheduleAutoLoad();
                    },
                  ),
                ),
            ],
          ),
        ),
      ),

      const SizedBox(height: 18),

      // Result count
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'All exercises',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _serif(24, weight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.5),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Container(
                key: ValueKey(totalResults),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _P.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _P.red.withValues(alpha: 0.55)),
                ),
                child: Text(
                  totalResults == 1 ? '1 EXERCISE' : '$totalResults EXERCISES',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _caps(9, color: _P.red, spacing: 1.4),
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      const _Scribble(width: 70, color: _P.red),
      const SizedBox(height: 16),
    ];

    // ---------------- BODY WIDGETS ----------------
    final body = <Widget>[];

    // Your built-in library
    if (localExercises.isNotEmpty) {
      body.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            header: true,
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: _P.green,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 9),
                Text('YOUR EXERCISE LIBRARY',
                    style: _caps(10, color: _P.green, spacing: 1.8)),
              ],
            ),
          ),
        ),
      );

      for (var i = 0; i < localExercises.length; i++) {
        final exercise = localExercises[i];
        final key = 'local-${exercise.id}';

        body.add(
          _Reveal(
            key: ValueKey(key),
            animate: _revealed.add(key),
            delay: Duration(milliseconds: 40 * (i < 8 ? i : 8)),
            dy: 20,
            child: _LocalCard(
              exercise: exercise,
              onTap: () => _openDetail(exercise),
            ),
          ),
        );
      }

      body.add(const SizedBox(height: 14));
    }

    // ExerciseDB library header
    body.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Semantics(
                header: true,
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: _P.blue,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        'EXERCISEDB LIBRARY',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _caps(10, color: _P.blue, spacing: 1.8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.cloud_download_outlined,
                color: _P.inkSoft, size: 15),
            const SizedBox(width: 5),
            Flexible(
              flex: 2,
              child: Text(
                _isSearching
                    ? '${apiExercises.length} found'
                    : (catalog.total > 0
                        ? '${catalog.exercises.length} of ${catalog.total} loaded'
                        : '${catalog.exercises.length} loaded'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _serif(12, style: FontStyle.italic, color: _P.inkSoft),
              ),
            ),
          ],
        ),
      ),
    );

    // ExerciseDB library content
    if (_isSearching) {
      // ----- Search mode -----
      if (searchPending) {
        body.addAll(_skeletons(5));
      } else if (catalog.searchError != null) {
        body.add(_ApiError(error: catalog.searchError, onRetry: _searchNow));
      } else if (apiExercises.isEmpty) {
        body.add(const _ApiEmpty());
      } else {
        for (var i = 0; i < apiExercises.length; i++) {
          body.add(_apiItem(apiExercises[i], i));
        }
      }
    } else {
      // ----- Browse mode (infinite scroll) -----
      if (catalog.isLoading && catalog.exercises.isEmpty) {
        body.addAll(_skeletons(5));
      } else if (catalog.error != null && catalog.exercises.isEmpty) {
        body.add(_ApiError(error: catalog.error, onRetry: notifier.refresh));
      } else {
        if (apiExercises.isEmpty) {
          if (waitingForMore) {
            // More pages are on the way: never flash an empty state.
            body.addAll(_skeletons(2));
          } else if (catalog.error == null) {
            body.add(const _ApiEmpty());
          }
        }

        for (var i = 0; i < apiExercises.length; i++) {
          body.add(_apiItem(apiExercises[i], i));
        }

        // Footer
        final showFooter = !(apiExercises.isEmpty && waitingForMore);

        if (showFooter) {
          if (catalog.isLoadingMore) {
            body.add(const _LoadMoreCard(loading: true, onTap: null));
          } else if (catalog.error != null) {
            body.add(
              _ApiError(
                error: catalog.error,
                onRetry: notifier.retryNextPage,
                compact: true,
              ),
            );
          } else if (catalog.hasNextPage) {
            if (capReached) {
              body.add(
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Showing matches from the first $_autoLoadCap loaded '
                    'exercises. Load more to keep looking.',
                    textAlign: TextAlign.center,
                    style:
                        _serif(12, style: FontStyle.italic, color: _P.inkSoft),
                  ),
                ),
              );
            }
            body.add(
              _LoadMoreCard(loading: false, onTap: _loadMoreManually),
            );
          } else if (catalog.exercises.isNotEmpty) {
            body.add(const _EndOfList());
          }
        }
      }
    }

    body.add(const SizedBox(height: 15));

    // ListView.builder only builds what is on screen, so hundreds of loaded
    // exercises stay fast and light on memory.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: _PaperBackground(
        child: ListView.builder(
          controller: _scroll,
          physics: const BouncingScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
          itemCount: header.length + body.length,
          itemBuilder: (context, index) {
            if (index < header.length) return header[index];
            return body[index - header.length];
          },
        ),
      ),
    );
  }

  InputDecoration _searchDecoration({required Widget suffix}) {
    OutlineInputBorder border(Color c, [double w = 1.1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );

    return InputDecoration(
      hintText: 'Search exercises, muscles, equipment...',
      hintStyle: _body(14, color: _P.inkSoft.withValues(alpha: 0.7)),
      prefixIcon: const Icon(Icons.search_rounded, color: _P.blue),
      suffixIcon: suffix,
      filled: true,
      fillColor: _P.sheet,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      border: border(_P.rule),
      enabledBorder: border(_P.rule),
      focusedBorder: border(_P.blue, 1.8),
    );
  }

  /// Handles an explicit tap separately from automatic pagination.
  ///
  /// The catalog notifier owns request state and error handling. This method
  /// prevents duplicate taps, gives immediate haptic feedback, and leaves the
  /// provider responsible for updating the visible list.
  Future<void> _loadMoreManually() async {
    final catalog = ref.read(apiExerciseCatalogProvider);

    if (catalog.isLoading || catalog.isLoadingMore || !catalog.hasNextPage) {
      return;
    }

    HapticFeedback.selectionClick();

    await ref.read(apiExerciseCatalogProvider.notifier).loadNextPage();

    if (!mounted) return;

    final updated = ref.read(apiExerciseCatalogProvider);
    if (updated.exercises.length > catalog.exercises.length) {
      setState(() {
        _stalled = false;
        _lastAutoLength = -1;
      });
    }
  }

  Widget _apiItem(ApiExercise exercise, int i) {
    final key = 'api-${exercise.id}';

    return _Reveal(
      key: ValueKey(key),
      // Only the first screenful animates in, and only once per item.
      animate: i < 8 && _revealed.add(key),
      delay: Duration(milliseconds: 35 * i),
      dy: 18,
      child: _ApiExerciseCard(
        exercise: exercise,
        onTap: () => _openApiDetail(exercise),
      ),
    );
  }

  List<Widget> _skeletons(int count) => [
        for (var i = 0; i < count; i++) _SkeletonCard(delay: i * 120),
      ];
}

// ============================================================
// ERROR CLASSIFICATION
// ============================================================

enum _ErrorKind { rateLimited, offline, other }

final RegExp _rateLimitPattern = RegExp(
  r'\b429\b|rate[\s_-]?limit|too many requests|\bbusy\b|throttl',
  caseSensitive: false,
);

final RegExp _offlinePattern = RegExp(
  r'socket|connection|network|host lookup|timed? ?out|timeout|internet|'
  r'offline|could not reach|unreachable|handshake',
  caseSensitive: false,
);

/// The catalog stores errors as strings, so classify by their text.
_ErrorKind _classifyError(Object? error) {
  final text = '$error';
  if (_rateLimitPattern.hasMatch(text)) return _ErrorKind.rateLimited;
  if (_offlinePattern.hasMatch(text)) return _ErrorKind.offline;
  return _ErrorKind.other;
}

// ============================================================
// EXERCISE CARDS
// ============================================================

class _LocalCard extends StatelessWidget {
  final Exercise exercise;
  final VoidCallback onTap;

  const _LocalCard({required this.exercise, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tint = _accentFor(exercise.muscle);
    final levelColor = _levelColor(exercise.level);

    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label: '${exercise.name}. ${exercise.muscle}, ${exercise.equipment}. '
          '${exercise.level}. Opens exercise details.',
      child: _Sheet(
        onTap: onTap,
        radius: 12,
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tint.withValues(alpha: 0.6)),
              ),
              child: Icon(Icons.fitness_center_rounded, color: tint, size: 22),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    exercise.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _serif(17, weight: FontWeight.w700, height: 1.2),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${exercise.muscle} · ${exercise.equipment}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _body(11),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    exercise.category.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _caps(9, color: tint, spacing: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: levelColor.withValues(alpha: 0.7), width: 1.2),
                    ),
                    child: Text(
                      exercise.level.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: _caps(8.5,
                          color: levelColor,
                          spacing: 1.1,
                          weight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: _P.inkSoft,
                  size: 20,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ApiExerciseCard extends StatelessWidget {
  final ApiExercise exercise;
  final VoidCallback onTap;

  const _ApiExerciseCard({
    required this.exercise,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final muscle = exercise.targetMuscles.isNotEmpty
        ? _capitalize(exercise.targetMuscles.first)
        : 'General';

    final equipment = exercise.equipments.isNotEmpty
        ? exercise.equipments.map(_capitalize).join(', ')
        : 'Not specified';

    final tint = _accentFor(muscle);

    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label: '${_capitalize(exercise.name)}. Targets $muscle. '
          'Equipment: $equipment. Opens demonstration.',
      child: _Sheet(
        onTap: onTap,
        radius: 12,
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        child: Row(
          children: [
            // Photo-style frame around the thumbnail
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _P.rule),
                boxShadow: const [
                  BoxShadow(
                      color: _P.shadow, blurRadius: 6, offset: Offset(0, 3)),
                ],
              ),
              child: _Thumb(url: exercise.gifUrl, size: 80, radius: 3),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _capitalize(exercise.name),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _serif(16, weight: FontWeight.w700, height: 1.2),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border:
                              Border.all(color: tint.withValues(alpha: 0.6)),
                        ),
                        child: Text(
                          muscle.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _caps(8.5, color: tint, spacing: 1.2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    equipment,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _body(11),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      const Icon(
                        Icons.play_circle_outline_rounded,
                        size: 14,
                        color: _P.red,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'View demonstration',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _serif(12,
                              style: FontStyle.italic,
                              weight: FontWeight.w700,
                              color: _P.red),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _P.inkSoft),
          ],
        ),
      ),
    );
  }
}

/// Static list thumbnail of a (possibly animated) GIF.
///
/// It decodes at a small size, keeps only the FIRST frame and then detaches
/// from the image stream, so the GIF stops animating and decoding. Many
/// animating GIFs in a long list would cost CPU and memory; the animated
/// version is shown only in the detail sheet.
class _Thumb extends StatefulWidget {
  final String url;
  final double size;
  final double radius;

  const _Thumb({
    required this.url,
    required this.size,
    required this.radius,
  });

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  static const int _decodeWidth = 512;

  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _info;
  String? _resolvedUrl;
  bool _failed = false;
  bool _resolving = false;
  bool _retrying = false;
  int _autoRetries = 0;
  Timer? _retryTimer;
  ImageProvider<Object>? _provider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _Thumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _retryTimer?.cancel();
      _autoRetries = 0;
      _retrying = false;
      _resolve();
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _detach();
    _info?.dispose();
    _info = null;
    super.dispose();
  }

  void _detach() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) stream.removeListener(listener);
    _stream = null;
    _listener = null;
  }

  void _resolve({bool force = false}) {
    final url = widget.url;
    if (!force && _resolvedUrl == url) return;
    _resolvedUrl = url;

    _detach();
    _info?.dispose();
    _info = null;
    _failed = false;

    if (url.isEmpty) {
      _failed = true;
      return;
    }

    final provider = ResizeImage(NetworkImage(url), width: _decodeWidth);
    _provider = provider;
    final stream = provider.resolve(createLocalImageConfiguration(context));

    void onImage(ImageInfo info, bool synchronousCall) {
      if (!identical(_stream, stream)) {
        info.dispose();
        return;
      }

      // First frame received: stop listening so the GIF stops animating.
      _retryTimer?.cancel();
      _retrying = false;
      _autoRetries = 0;
      _detach();

      if (!mounted) {
        info.dispose();
        return;
      }

      if (_resolving) {
        _info?.dispose();
        _info = info;
      } else {
        setState(() {
          _info?.dispose();
          _info = info;
        });
      }
    }

    void onError(Object error, StackTrace? stackTrace) {
      if (!identical(_stream, stream)) return;
      _detach();

      final status = error is NetworkImageLoadException
          ? 'HTTP ${error.statusCode}'
          : error.runtimeType.toString();
      debugPrint('EVOLVE GIF thumbnail failed: $url | $status | $error');

      if (isRetryableGifError(error) && _autoRetries < 3 && !_retrying) {
        _retrying = true;
        final retry = ++_autoRetries;
        final delay = exerciseGifRetryDelay(retry);
        debugPrint(
          'EVOLVE GIF thumbnail retry scheduled: $url '
          'in ${delay.inMilliseconds}ms ($retry/3)',
        );
        _retryTimer = Timer(delay, () async {
          await _provider?.evict();
          if (!mounted) return;
          _retrying = false;
          _resolve(force: true);
        });
        return;
      }

      if (_resolving) {
        _failed = true;
      } else if (mounted) {
        setState(() => _failed = true);
      }
    }

    final listener = ImageStreamListener(onImage, onError: onError);

    _stream = stream;
    _listener = listener;

    _resolving = true;
    stream.addListener(listener);
    _resolving = false;
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;

    final Widget child;
    final Object stateKey;

    if (info != null) {
      stateKey = 'image';
      child = RawImage(
        image: info.image,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
      );
    } else if (_failed) {
      stateKey = 'failed';
      child = Container(
        color: _P.paper,
        alignment: Alignment.center,
        child: const Icon(
          Icons.fitness_center_rounded,
          color: _P.red,
          size: 27,
        ),
      );
    } else {
      stateKey = 'loading';
      child = Container(
        color: _P.paper,
        alignment: Alignment.center,
        child: Icon(
          Icons.fitness_center_rounded,
          color: _P.inkSoft.withValues(alpha: 0.35),
          size: 27,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: SizedBox(
            key: ValueKey(stateKey),
            width: widget.size,
            height: widget.size,
            child: child,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// API EXERCISE DETAIL
// ============================================================

class _ApiDetail extends StatelessWidget {
  final ApiExercise exercise;

  const _ApiDetail({required this.exercise});

  Widget _sectionTitle(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        header: true,
        child: Row(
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
            Text(
              title.toUpperCase(),
              style: _caps(11, color: color, spacing: 1.8),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoSection(String title, List<String> values, Color color) {
    if (values.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(title, color),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: values.map((value) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: 0.6)),
                ),
                child: Text(
                  _capitalize(value),
                  style: _body(12, color: color, weight: FontWeight.w700),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Staggered entrance for the sheet content.
    var order = 0;

    Widget reveal(Widget child) {
      final step = order < 12 ? order : 12;
      order++;

      return _Reveal(
        delay: Duration(milliseconds: 100 + 45 * step),
        dy: 16,
        duration: const Duration(milliseconds: 450),
        child: child,
      );
    }

    final steps = exercise.instructions
        .map(_cleanInstruction)
        .where((step) => step.isNotEmpty)
        .toList();

    return DefaultTextStyle.merge(
      style: const TextStyle(color: _P.ink),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            22,
            12,
            22,
            MediaQuery.viewInsetsOf(context).bottom + 25,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Handle(),
              const SizedBox(height: 22),
              reveal(
                Text('EXERCISE DEMONSTRATION',
                    style: _caps(10, color: _P.red, spacing: 2.8)),
              ),
              const SizedBox(height: 6),
              reveal(
                Semantics(
                  header: true,
                  child: Text(
                    _capitalize(exercise.name),
                    style: _serif(28, weight: FontWeight.w700, height: 1.1),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const _Scribble(width: 100, color: _P.blue),
              const SizedBox(height: 18),
              reveal(
                // Taped-in photograph
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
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
                            aspectRatio: 1.15,
                            child: Container(
                              color: Colors.white,
                              child: exercise.gifUrl.isNotEmpty
                                  ? ExerciseGifImage(
                                      url: exercise.gifUrl,
                                      fit: BoxFit.contain,
                                      cacheWidth: 512,
                                      semanticLabel:
                                          'Animated demonstration of '
                                          '${_capitalize(exercise.name)}',
                                      errorBuilder: (context, retry) =>
                                          Container(
                                        color: _P.paper,
                                        alignment: Alignment.center,
                                        child: IconButton(
                                          tooltip: 'Retry GIF',
                                          onPressed: retry,
                                          icon: const Icon(
                                            Icons.image_not_supported_outlined,
                                            color: _P.inkSoft,
                                            size: 40,
                                          ),
                                        ),
                                      ),
                                      loadingBuilder: (context) => Container(
                                        color: _P.paper,
                                        alignment: Alignment.center,
                                        child: const CircularProgressIndicator(
                                          color: _P.blue,
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : Container(
                                      color: _P.paper,
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.fitness_center_rounded,
                                        size: 40,
                                        color: _P.red,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                      const Positioned(
                        top: -9,
                        left: 0,
                        right: 0,
                        child: Center(child: _Tape(angle: -0.03)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 26),
              reveal(
                _infoSection(
                    'Primary target muscles', exercise.targetMuscles, _P.red),
              ),
              reveal(
                _infoSection(
                    'Secondary muscles', exercise.secondaryMuscles, _P.orange),
              ),
              reveal(_infoSection('Body parts', exercise.bodyParts, _P.teal)),
              reveal(_infoSection(
                  'Equipment required', exercise.equipments, _P.purple)),
              if (steps.isNotEmpty) ...[
                reveal(_sectionTitle('How to perform', _P.blue)),
                const SizedBox(height: 3),
                for (var i = 0; i < steps.length; i++)
                  reveal(
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _P.accents[i % _P.accents.length]
                                  .withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _P.accents[i % _P.accents.length]
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: _serif(
                                13,
                                weight: FontWeight.w700,
                                style: FontStyle.italic,
                                color: _P.accents[i % _P.accents.length],
                                height: 1,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                steps[i],
                                style: _body(13.5, color: _P.ink, height: 1.55),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              reveal(
                _StickyNote(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: _P.brown,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Start with a light weight, move slowly, and focus on correct technique. Stop if you feel pain.',
                          style: _serif(13,
                              style: FontStyle.italic,
                              height: 1.45,
                              color: _P.ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              reveal(const _DoneButton()),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// API STATES
// ============================================================

/// Pulsing placeholder card shown while exercises load.
class _SkeletonCard extends StatefulWidget {
  final int delay;

  const _SkeletonCard({required this.delay});

  @override
  State<_SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<_SkeletonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(Duration(milliseconds: widget.delay), () {
      if (!mounted) return;

      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1;
      } else {
        _controller.repeat(reverse: true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Widget _bar(double width, double height) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: _P.rule.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(6),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 1.0).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
        ),
        child: _Sheet(
          radius: 12,
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          child: Row(
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: _P.rule.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bar(150, 13),
                    const SizedBox(height: 10),
                    _bar(110, 10),
                    const SizedBox(height: 12),
                    _bar(80, 9),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApiError extends StatelessWidget {
  final VoidCallback onRetry;
  final Object? error;
  final bool compact;

  const _ApiError({
    required this.onRetry,
    required this.error,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (icon, title, message) = switch (_classifyError(error)) {
      _ErrorKind.rateLimited => (
          Icons.hourglass_top_rounded,
          'Server is busy',
          'ExerciseDB is limiting requests right now. '
              'Please try again in a moment.',
        ),
      _ErrorKind.offline => (
          Icons.wifi_off_rounded,
          'No connection',
          'Check your internet connection and try again.',
        ),
      _ErrorKind.other => (
          Icons.cloud_off_rounded,
          compact
              ? 'Could not load more exercises'
              : 'Unable to load online exercises',
          'Something went wrong. Please try again.',
        ),
    };

    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _Sheet(
          ruled: true,
          tape: !compact,
          radius: 10,
          padding: EdgeInsets.all(compact ? 14 : 22),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                _Pulse(
                  child: Icon(icon, color: _P.red, size: 32),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: _serif(20, weight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: _body(12),
                ),
                const SizedBox(height: 14),
                _PaperButton(
                  label: 'Try again',
                  icon: Icons.refresh_rounded,
                  onTap: onRetry,
                  expand: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ApiEmpty extends StatelessWidget {
  const _ApiEmpty();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _Sheet(
        ruled: true,
        tape: true,
        radius: 10,
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        child: const SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              _Pulse(
                child: Icon(Icons.search_off_rounded, color: _P.blue, size: 34),
              ),
              SizedBox(height: 10),
              _SerifLine('No online exercises found'),
              SizedBox(height: 6),
              Text(
                'Try another search or muscle group.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: _P.inkSoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SerifLine extends StatelessWidget {
  final String text;

  const _SerifLine(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: TextAlign.center,
        style: _serif(20, weight: FontWeight.w700),
      );
}

class _EndOfList extends StatelessWidget {
  const _EndOfList();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: _DashedRule(),
          ),
          const SizedBox(height: 12),
          Text("You've reached the end",
              style: _serif(14, style: FontStyle.italic, color: _P.inkSoft)),
        ],
      ),
    );
  }
}

class _LoadMoreCard extends StatelessWidget {
  final bool loading;
  final VoidCallback? onTap;

  const _LoadMoreCard({required this.loading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final label = loading ? 'Loading exercises...' : 'Load more exercises';

    return Semantics(
      button: !loading,
      excludeSemantics: true,
      label: label,
      onTap: loading ? null : onTap,
      child: _Pressable(
        onTap: loading ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: _P.red.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: _P.red.withValues(alpha: 0.6), width: 1.3),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading)
                const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _P.red,
                  ),
                )
              else
                const Icon(Icons.expand_more_rounded, color: _P.red),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _caps(11,
                      color: _P.red, spacing: 1.8, weight: FontWeight.w800),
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
// LOCAL EXERCISE DETAIL
// ============================================================

class _Detail extends StatelessWidget {
  final Exercise e;

  const _Detail(this.e);

  Widget _detailRow(String title, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: _caps(10, color: color, spacing: 1.8),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: _serif(17, weight: FontWeight.w600, height: 1.35),
          ),
          const SizedBox(height: 10),
          const _DashedRule(alpha: 0.5),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var order = 0;

    Widget reveal(Widget child) {
      final step = order < 12 ? order : 12;
      order++;

      return _Reveal(
        delay: Duration(milliseconds: 120 + 45 * step),
        dy: 16,
        duration: const Duration(milliseconds: 450),
        child: child,
      );
    }

    final tint = _accentFor(e.muscle);

    return DefaultTextStyle.merge(
      style: const TextStyle(color: _P.ink),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            24,
            12,
            24,
            MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Handle(),
              const SizedBox(height: 22),
              reveal(
                Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: tint.withValues(alpha: 0.7)),
                      ),
                      child: Icon(
                        Icons.fitness_center_rounded,
                        color: tint,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              e.name,
                              style: _serif(26,
                                  weight: FontWeight.w700, height: 1.1),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${e.muscle} · ${e.level}'.toUpperCase(),
                            style: _caps(10, color: tint, spacing: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const _Scribble(width: 100, color: _P.blue),
              const SizedBox(height: 22),
              reveal(_detailRow('Target muscle', e.muscle, _P.red)),
              reveal(
                _detailRow(
                  'Secondary muscles',
                  e.secondary.isEmpty
                      ? 'Not specified'
                      : e.secondary.join(', '),
                  _P.orange,
                ),
              ),
              reveal(_detailRow('Equipment', e.equipment, _P.purple)),
              reveal(_detailRow('Difficulty', e.level, _levelColor(e.level))),
              reveal(_detailRow('Category', e.category, _P.teal)),
              reveal(_detailRow('Recommended reps', e.reps, _P.blue)),
              reveal(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: _P.blue,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Text('HOW TO PERFORM',
                              style: _caps(11, color: _P.blue, spacing: 1.8)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      e.how,
                      style: _body(14.5, color: _P.ink, height: 1.6),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              reveal(
                _StickyNote(
                  color: const Color(0xFFF2C9C0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const _Pulse(
                            amount: 0.15,
                            child: Icon(
                              Icons.warning_amber_rounded,
                              color: _P.red,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'COMMON MISTAKE',
                              style: _caps(11, color: _P.red, spacing: 1.8),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Text(
                        e.mistake,
                        style: _serif(14,
                            style: FontStyle.italic,
                            height: 1.5,
                            color: _P.ink),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              reveal(const _DoneButton()),
            ],
          ),
        ),
      ),
    );
  }
}

class _DoneButton extends StatelessWidget {
  const _DoneButton();

  @override
  Widget build(BuildContext context) {
    return _PaperButton(
      label: 'Done',
      onTap: () => Navigator.pop(context),
    );
  }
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
  final VoidCallback? onTap;

  const _Sheet({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 14,
    this.ruled = false,
    this.tape = false,
    this.color = _P.sheet,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        color: color,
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

    // Space above tape so it never gets clipped by neighbours.
    if (tape) out = Padding(padding: const EdgeInsets.only(top: 6), child: out);

    if (onTap != null) {
      out = Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _Pressable(onTap: onTap, scale: 0.985, child: out),
      );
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

/// Yellow (or tinted) sticky note, slightly crooked.
class _StickyNote extends StatelessWidget {
  final Widget child;
  final Color color;

  const _StickyNote({required this.child, this.color = _P.yellow});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.008,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 17),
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

class _PaperButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool expand;

  const _PaperButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final button = _Pressable(
      onTap: onTap,
      scale: 0.97,
      child: Container(
        height: 48,
        padding: EdgeInsets.symmetric(horizontal: expand ? 0 : 22),
        decoration: BoxDecoration(
          color: _P.red,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
          boxShadow: const [
            BoxShadow(color: _P.shadow, blurRadius: 8, offset: Offset(0, 4)),
          ],
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 8),
            ],
            Text(
              label.toUpperCase(),
              style: _caps(12,
                  color: Colors.white, spacing: 2, weight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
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
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
      return;
    }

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

/// Round ink stamp with a dumbbell that drops onto the header.
class _DumbbellStamp extends StatefulWidget {
  const _DumbbellStamp();

  @override
  State<_DumbbellStamp> createState() => _DumbbellStampState();
}

class _DumbbellStampState extends State<_DumbbellStamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
      return;
    }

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
    return ExcludeSemantics(
      child: AnimatedBuilder(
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
        child: const SizedBox(
          width: 60,
          height: 60,
          child: CustomPaint(
            painter: _StampRingPainter(),
            child: Center(
              child:
                  Icon(Icons.fitness_center_rounded, color: _P.red, size: 26),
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
// ANIMATED WIDGETS
// ============================================================

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // The parent strip is 46px tall, so the whole strip height is tappable
    // while the visible pill keeps its 40px design height.
    return Semantics(
      button: true,
      selected: selected,
      label: 'Filter by $label',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Align(
          alignment: Alignment.center,
          child: AnimatedScale(
            scale: selected ? 1.05 : 1.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              height: 40,
              constraints: const BoxConstraints(minWidth: 44),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? Color.alphaBlend(color.withValues(alpha: 0.16), _P.sheet)
                    : _P.sheet,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? color : _P.rule,
                  width: selected ? 1.6 : 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: selected
                        ? color.withValues(alpha: 0.28)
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
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutBack,
                    child: selected
                        ? Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(Icons.check_circle_rounded,
                                color: color, size: 15),
                          )
                        : const SizedBox.shrink(),
                  ),
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 280),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? color : _P.inkSoft,
                    ),
                    child: Text(label, maxLines: 1),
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

/// Fades and slides its child in after [delay].
/// Set [animate] to false to show the child immediately.
/// Also shows the child immediately when the system asks to reduce motion.
class _Reveal extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final Duration duration;
  final double dy;
  final bool animate;

  const _Reveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 500),
    this.dy = 22,
    this.animate = true,
  });

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  Timer? _timer;
  bool _started = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_started) return;
    _started = true;

    if (!widget.animate || MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      return;
    }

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

class _Pulse extends StatefulWidget {
  final Widget child;
  final double amount;

  const _Pulse({
    required this.child,
    this.amount = 0.12,
  });

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween<double>(begin: 1.0, end: 1.0 + widget.amount).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: widget.child,
    );
  }
}

class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  const _Pressable({
    required this.child,
    this.onTap,
    this.scale = 0.97,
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
        scale: _down ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

// ============================================================
// HELPERS
// ============================================================

String _capitalize(String value) {
  if (value.isEmpty) return value;

  return value
      .split(' ')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
}

/// ExerciseDB steps look like "Step:1 Stand up..." (or "Step 1: ...").
String _cleanInstruction(String value) {
  return value
      .replaceFirst(
        RegExp(r'^\s*step\s*:?\s*\d+\s*[:.\-]?\s*', caseSensitive: false),
        '',
      )
      .trim();
}
