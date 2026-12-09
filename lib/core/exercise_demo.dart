import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data.dart';

// ============================================================
// EVOLVE — EXERCISE DEMONSTRATION LOOKUP (ExerciseDB)
//
// Local exercise IDs stay tied to EVOLVE's workout history. Custom routines
// use prefixed ExerciseDB IDs and resolve directly to their own API record.
//
// How it works:
//   1. Several search phrases are tried (ExerciseDB names things its own way,
//      e.g. "dumbbell incline bench press" for "Incline Dumbbell Press").
//   2. EVERY result of EVERY phrase is scored (name words, equipment, muscle)
//      and the best one wins, so one unlucky phrase can't cause a miss.
//   3. A phrase that fails (rate limit, timeout) never aborts the lookup.
//   4. Failures are NOT cached, so reopening the screen or tapping retry
//      really asks the server again.
// ============================================================

/// Lookup used by the routine previews and the live workout cards.
final liveApiExerciseProvider =
    FutureProvider.autoDispose.family<ApiExercise?, String>(
  (ref, exerciseId) async {
    if (isApiExerciseRoutineId(exerciseId)) {
      final apiExercise = await ref.read(exerciseApiProvider).fetchExerciseById(
            apiExerciseIdFromRoutineId(exerciseId),
          );
      ref.keepAlive();
      return apiExercise;
    }

    final local = exById[exerciseId];
    if (local == null) return null;

    final api = ref.read(exerciseApiProvider);

    // Throws if the server could not be reached (nothing is cached then).
    final match = await findExerciseDemo(api, local);

    // Only successful lookups (including "no match") are kept for the session.
    ref.keepAlive();

    return match;
  },
);

/// Search phrases to try, most likely first. ExerciseDB names are lowercase
/// and usually start with the equipment ("barbell bench press").
const Map<String, List<String>> _demoAliases = {
  'bench': ['barbell bench press', 'bench press', 'flat bench press'],
  'incdb': [
    'dumbbell incline bench press',
    'incline dumbbell press',
    'dumbbell incline press',
  ],
  'ohp': [
    'dumbbell seated shoulder press',
    'dumbbell shoulder press',
    'shoulder press',
  ],
  'lat': ['dumbbell lateral raise', 'lateral raise', 'side raise'],
  'pushdown': [
    'cable pushdown',
    'triceps pushdown',
    'cable triceps pushdown',
    'rope pushdown',
  ],
  'row': ['barbell bent over row', 'barbell row', 'bent over row'],
  'pulldown': ['cable lat pulldown', 'lat pulldown'],
  'curl': ['dumbbell biceps curl', 'dumbbell curl', 'biceps curl'],
  'facepull': [
    'cable face pull',
    'face pull',
    'rope face pull',
    'cable rear delt row',
  ],
  'squat': ['barbell squat', 'barbell full squat', 'back squat'],
  'rdl': ['barbell romanian deadlift', 'romanian deadlift'],
  'legpress': ['leg press', 'sled leg press', 'lever leg press'],
  'calf': ['standing calf raise', 'calf raise', 'barbell standing calf raise'],
  'plank': ['plank', 'front plank', 'forearm plank'],
  'hlr': ['hanging leg raise', 'hanging straight leg raise'],
  'run': ['run', 'treadmill run', 'running', 'jogging'],
};

/// A candidate must reach this score to be shown. Below it we prefer
/// "No matching demonstration" over showing an unrelated exercise.
const double _acceptScore = 0.7;

/// Finds the best ExerciseDB entry for [local], or null if there is none.
///
/// Throws [ExerciseApiException] only when nothing could be found AND at
/// least one search failed (so the UI can offer a real retry).
Future<ApiExercise?> findExerciseDemo(
  ExerciseApi api,
  Exercise local,
) async {
  final queries = _queriesFor(local);
  final wantedSets = <Set<String>>[
    for (final query in queries) _tokens(query),
  ];

  ApiExercise? best;
  var bestScore = 0.0;
  var bestQuery = '';

  ExerciseApiException? lastError;

  for (final query in queries) {
    final List<ApiExercise> results;

    try {
      results = await api.searchExercises(query);
    } on ExerciseApiException catch (error) {
      if (error.retryable) rethrow;
      lastError = error;
      debugPrint('EVOLVE demo: "$query" failed -> ${error.message}');
      continue;
    } catch (_) {
      throw const ExerciseApiException(
        'Could not reach ExerciseDB.',
        retryable: true,
      );
    }

    for (final candidate in results) {
      if (candidate.gifUrl.trim().isEmpty) continue;

      final score = _score(local, wantedSets, candidate);

      // Higher score wins; on a tie the shorter (more generic) name wins.
      final better = score > bestScore ||
          (best != null &&
              score == bestScore &&
              candidate.name.length < best.name.length);

      if (better) {
        best = candidate;
        bestScore = score;
        bestQuery = query;
      }
    }

    // The search endpoint already returns relevant candidates; a good match
    // is enough and avoids spending more of the API's request budget.
    if (bestScore >= _acceptScore) break;
  }

  if (best != null && bestScore >= _acceptScore) {
    debugPrint(
      'EVOLVE demo: ${local.name} -> "${best.name}" '
      '(score ${bestScore.toStringAsFixed(2)}, query "$bestQuery")',
    );
    return best;
  }

  // Nothing good found AND some searches failed: report the failure instead
  // of claiming the exercise doesn't exist (it may just be a rate limit).
  if (lastError != null) throw lastError;

  debugPrint(
    'EVOLVE demo: no match for ${local.name} '
    '(best score ${bestScore.toStringAsFixed(2)}'
    '${best == null ? '' : ', closest "${best.name}"'})',
  );

  return null;
}

// ------------------------------------------------------------
// Queries
// ------------------------------------------------------------

List<String> _queriesFor(Exercise local) {
  final seen = <String>{};
  final queries = <String>[];

  void add(String query) {
    final key = _normalize(query);
    if (key.isNotEmpty && seen.add(key)) queries.add(query);
  }

  for (final alias in _demoAliases[local.id] ?? const <String>[]) {
    add(alias);
  }

  add(local.name);

  // Last-resort shorter phrase, e.g. "barbell bench press" -> "bench press".
  final words = _normalize(local.name).split(' ');
  if (words.length >= 3) add(words.sublist(words.length - 2).join(' '));

  // Keep the number of requests small - the free server is rate limited.
  return queries.take(6).toList();
}

// ------------------------------------------------------------
// Scoring
// ------------------------------------------------------------

const Set<String> _stopWords = {
  'the',
  'a',
  'an',
  'of',
  'with',
  'to',
  'on',
  'and',
  'exercise',
  'v',
  'version',
  'male',
  'female',
};

/// Words that turn one exercise into a different one.
/// A candidate containing one of these (that we did not ask for) is penalised.
const Set<String> _strongVariants = {
  'incline',
  'decline',
  'reverse',
  'single',
  'one',
  'close',
  'wide',
  'sumo',
  'jump',
  'knee',
  'knees',
  'isometric',
};

const Set<String> _weakVariants = {
  'seated',
  'lying',
  'kneeling',
  'alternate',
  'alternating',
  'standing',
  'front',
  'behind',
  'side',
};

String _normalize(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Very small stemmer: "dumbbells" -> "dumbbell", "triceps" -> "tricep".
String _stem(String word) {
  if (word == 'db') return 'dumbbell';
  if (word == 'bb') return 'barbell';

  if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) {
    return word.substring(0, word.length - 1);
  }

  return word;
}

Set<String> _tokens(String value) => _normalize(value)
    .split(' ')
    .where((word) => word.isNotEmpty && !_stopWords.contains(word))
    .map(_stem)
    .toSet();

Set<String> _equipmentKeys(String equipment) {
  switch (equipment.toLowerCase()) {
    case 'barbell':
      return {'barbell', 'olympic', 'ez'};
    case 'dumbbells':
      return {'dumbbell'};
    case 'cable':
      return {'cable'};
    case 'machine':
      return {'machine', 'lever', 'leverage', 'sled', 'smith'};
    case 'bodyweight':
      return {'body', 'bodyweight'};
    case 'pull-up bar':
      return {'pull', 'bar', 'body'};
    case 'treadmill':
      return {'treadmill', 'cardio'};
    default:
      return _tokens(equipment);
  }
}

List<String> _muscleKeys(String muscle) {
  switch (muscle) {
    case 'Chest':
      return ['pector', 'chest'];
    case 'Back':
      return ['lat', 'back', 'trap', 'rhomboid', 'spine', 'erector'];
    case 'Shoulders':
      return ['delt', 'shoulder'];
    case 'Arms':
      return ['bicep', 'tricep', 'forearm', 'arm'];
    case 'Legs':
      return [
        'quad',
        'hamstring',
        'glute',
        'calve',
        'calf',
        'leg',
        'thigh',
        'adductor',
        'abductor',
      ];
    case 'Core':
      return ['abs', 'abdominal', 'core', 'oblique', 'waist'];
    case 'Cardio':
      return ['cardio'];
    default:
      return [muscle.toLowerCase()];
  }
}

/// 0.0 (unrelated) to 1.0 (same exercise).
double _score(
  Exercise local,
  List<Set<String>> wantedSets,
  ApiExercise candidate,
) {
  final candidateTokens = _tokens(candidate.name);
  if (candidateTokens.isEmpty) return 0;

  // Compare against every search phrase and keep the best.
  var best = 0.0;

  for (final wanted in wantedSets) {
    if (wanted.isEmpty) continue;

    final overlap = wanted.intersection(candidateTokens).length;
    final recall = overlap / wanted.length;
    final precision = overlap / candidateTokens.length;

    // The candidate must really contain most of the words we asked for.
    if (recall < 0.6) continue;

    var score = recall * 0.65 + precision * 0.2;

    for (final token in candidateTokens) {
      if (wanted.contains(token)) continue;

      if (_strongVariants.contains(token)) {
        score -= 0.3;
      } else if (_weakVariants.contains(token)) {
        score -= 0.12;
      }
    }

    if (score > best) best = score;
  }

  if (best <= 0) return 0;

  // Equipment agreement.
  final wantedEquipment = _equipmentKeys(local.equipment);
  final candidateEquipment = <String>{
    for (final item in candidate.equipments) ..._tokens(item),
    ...candidateTokens,
  };

  if (candidate.equipments.isNotEmpty || candidateTokens.isNotEmpty) {
    if (wantedEquipment.any(candidateEquipment.contains)) {
      best += 0.1;
    } else if (candidate.equipments.isNotEmpty) {
      best -= 0.08;
    }
  }

  // Muscle agreement.
  final muscleText = [
    ...candidate.targetMuscles,
    ...candidate.bodyParts,
  ].join(' ').toLowerCase();

  if (muscleText.isNotEmpty) {
    if (_muscleKeys(local.muscle).any(muscleText.contains)) {
      best += 0.05;
    } else {
      best -= 0.05;
    }
  }

  return best.clamp(0.0, 1.0).toDouble();
}
