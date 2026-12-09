import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _jsonObject(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return {
      for (final entry in value.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }
  return const {};
}

int _jsonInt(Object? value, int fallback) =>
    value is num && value.isFinite ? value.toInt() : fallback;

double _jsonDouble(Object? value, double fallback) =>
    value is num && value.isFinite ? value.toDouble() : fallback;

double? weightEntryFromJson(Object? value) {
  if (value is! num || !value.isFinite || value <= 0 || value > 500) {
    return null;
  }
  return value.toDouble();
}

double weightEntryToJson(double value) => value;

// ============================================================
// EVOLVE — DATA MODELS
// ============================================================

// ------------------------- EXERCISE -------------------------

class Exercise {
  final String id;
  final String name;
  final String muscle;
  final String equipment;
  final String level;
  final String category;
  final String reps;
  final String how;
  final String mistake;
  final List<String> secondary;

  const Exercise(
    this.id,
    this.name,
    this.muscle,
    this.secondary,
    this.equipment,
    this.level,
    this.category,
    this.reps,
    this.how,
    this.mistake,
  );
}

// ------------------------- API EXERCISE -------------------------

class ApiExercise {
  final String id;
  final String name;
  final String gifUrl;
  final List<String> bodyParts;
  final List<String> equipments;
  final List<String> targetMuscles;
  final List<String> secondaryMuscles;
  final List<String> instructions;

  const ApiExercise({
    required this.id,
    required this.name,
    required this.gifUrl,
    required this.bodyParts,
    required this.equipments,
    required this.targetMuscles,
    required this.secondaryMuscles,
    required this.instructions,
  });

  factory ApiExercise.fromJson(Map<String, dynamic> json) {
    List<String> readList(String key) {
      final value = json[key];

      if (value is List) {
        return value.map((item) => item.toString()).toList();
      }

      return [];
    }

    return ApiExercise(
      id: json['exerciseId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      gifUrl: _secureUrl(json['gifUrl']?.toString() ?? ''),
      bodyParts: readList('bodyParts'),
      equipments: readList('equipments'),
      targetMuscles: readList('targetMuscles'),
      secondaryMuscles: readList('secondaryMuscles'),
      instructions: readList('instructions'),
    );
  }
}

/// Android release builds block plain http:// traffic, so GIF links are
/// always upgraded to https://.
String _secureUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.startsWith('http://')) {
    return 'https://${trimmed.substring(7)}';
  }
  return trimmed;
}

// ------------------------- API EXERCISE PAGE -------------------------

class ApiExercisePage {
  final List<ApiExercise> exercises;
  final int total;
  final bool hasNextPage;
  final bool hasPreviousPage;
  final String? nextCursor;

  const ApiExercisePage({
    required this.exercises,
    required this.total,
    required this.hasNextPage,
    required this.hasPreviousPage,
    this.nextCursor,
  });

  factory ApiExercisePage.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] is Map<String, dynamic>
        ? json['meta'] as Map<String, dynamic>
        : throw const FormatException(
            'ExerciseDB response is missing pagination metadata.',
          );

    final data = json['data'] is List
        ? json['data'] as List
        : throw const FormatException(
            'ExerciseDB response is missing exercise data.',
          );
    final hasNextPage = meta['hasNextPage'];
    if (hasNextPage is! bool) {
      throw const FormatException(
        'ExerciseDB response has invalid pagination metadata.',
      );
    }

    final nextCursor = meta['nextCursor']?.toString();
    final exercises = data.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException(
          'ExerciseDB response contains an invalid exercise.',
        );
      }
      return ApiExercise.fromJson(item);
    }).toList();

    if (hasNextPage &&
        (exercises.isEmpty || nextCursor == null || nextCursor.isEmpty)) {
      throw const FormatException(
        'ExerciseDB reported another page without a usable cursor.',
      );
    }

    return ApiExercisePage(
      exercises: exercises,
      total: (meta['total'] as num?)?.toInt() ?? 0,
      hasNextPage: hasNextPage,
      hasPreviousPage: meta['hasPreviousPage'] == true,
      nextCursor: nextCursor,
    );
  }
}

// ------------------------- PLANNED EXERCISE -------------------------

class PlannedEx {
  final String id;
  final int sets;
  final int reps;
  final String? exerciseName;
  final List<String> targetMuscles;
  final String? equipment;

  const PlannedEx(
    this.id,
    this.sets,
    this.reps, {
    this.exerciseName,
    this.targetMuscles = const [],
    this.equipment,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sets': sets,
        'reps': reps,
        if (exerciseName != null) 'exerciseName': exerciseName,
        'targetMuscles': targetMuscles,
        if (equipment != null) 'equipment': equipment,
      };

  factory PlannedEx.fromJson(Map<String, dynamic> json) => PlannedEx(
        json['id']?.toString() ?? '',
        _jsonInt(json['sets'], 1),
        _jsonInt(json['reps'], 1),
        exerciseName: json['exerciseName'] is String
            ? json['exerciseName'] as String
            : null,
        targetMuscles: json['targetMuscles'] is List
            ? (json['targetMuscles'] as List)
                .whereType<String>()
                .toList(growable: false)
            : const [],
        equipment:
            json['equipment'] is String ? json['equipment'] as String : null,
      );
}

// ------------------------- WORKOUT ROUTINE -------------------------

class Routine {
  final String id;
  final String name;
  final List<PlannedEx> items;
  final String description;

  const Routine(
    this.id,
    this.name,
    this.items, {
    this.description = '',
  });

  int get totalSets =>
      items.fold(0, (total, exercise) => total + exercise.sets);

  int get totalExercises => items.length;

  int get totalPlannedReps =>
      items.fold(0, (total, exercise) => total + exercise.sets * exercise.reps);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'items': items.map((item) => item.toJson()).toList(growable: false),
      };

  factory Routine.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <PlannedEx>[];
    if (rawItems is List) {
      for (final rawItem in rawItems) {
        final item = _jsonObject(rawItem);
        if (item.isNotEmpty) items.add(PlannedEx.fromJson(item));
      }
    }

    return Routine(
      json['id']?.toString() ?? '',
      json['name']?.toString() ?? '',
      items,
      description: json['description']?.toString() ?? '',
    );
  }
}

const apiExerciseRoutineIdPrefix = 'api:';

String apiExerciseRoutineId(String exerciseId) =>
    '$apiExerciseRoutineIdPrefix$exerciseId';

bool isApiExerciseRoutineId(String id) =>
    id.startsWith(apiExerciseRoutineIdPrefix);

String apiExerciseIdFromRoutineId(String id) =>
    id.substring(apiExerciseRoutineIdPrefix.length);

bool isCustomRoutineId(String id) => id.startsWith('custom-');

String exerciseNameForPlanned(PlannedEx planned) =>
    exById[planned.id]?.name ?? planned.exerciseName ?? planned.id;

String exerciseMuscleForPlanned(PlannedEx planned) {
  final local = exById[planned.id];
  if (local != null) return local.muscle;
  return planned.targetMuscles.isEmpty ? '' : planned.targetMuscles.first;
}

String exerciseNameForId(
  String id, {
  Iterable<Routine> routines = const [],
  Iterable<Session> history = const [],
}) {
  final local = exById[id];
  if (local != null) return local.name;

  for (final session in history) {
    final name = session.exerciseNames[id];
    if (name != null && name.isNotEmpty) return name;
  }
  for (final routine in routines) {
    for (final planned in routine.items) {
      if (planned.id == id) return exerciseNameForPlanned(planned);
    }
  }
  return id;
}

bool apiExerciseMatchesMuscle(ApiExercise exercise, String selected) {
  final values = [
    ...exercise.targetMuscles,
    ...exercise.secondaryMuscles,
    ...exercise.bodyParts,
  ];
  return values.any((value) {
    final normalized = value.toLowerCase();
    switch (selected) {
      case 'Chest':
        return normalized.contains('chest') || normalized.contains('pector');
      case 'Back':
        return normalized.contains('back') ||
            normalized.contains('lat') ||
            normalized.contains('trap') ||
            normalized.contains('spine') ||
            normalized.contains('erector') ||
            normalized.contains('rhomboid') ||
            normalized.contains('levator');
      case 'Shoulders':
        return normalized.contains('shoulder') ||
            normalized.contains('delt') ||
            normalized.contains('rotator');
      case 'Arms':
        return normalized.contains('bicep') ||
            normalized.contains('tricep') ||
            normalized.contains('forearm') ||
            normalized.contains('upper arm') ||
            normalized.contains('lower arm');
      case 'Legs':
        return normalized.contains('leg') ||
            normalized.contains('quad') ||
            normalized.contains('hamstring') ||
            normalized.contains('glute') ||
            normalized.contains('calve') ||
            normalized.contains('calf') ||
            normalized.contains('thigh') ||
            normalized.contains('adductor') ||
            normalized.contains('abductor');
      case 'Core':
        return normalized.contains('abs') ||
            normalized.contains('abdominal') ||
            normalized.contains('core') ||
            normalized.contains('oblique') ||
            normalized.contains('waist') ||
            normalized.contains('serratus');
      case 'Cardio':
        return normalized.contains('cardio');
      default:
        return normalized.contains(selected.toLowerCase());
    }
  });
}

Map<String, dynamic> routineToJson(Routine routine) => routine.toJson();

Routine routineFromJson(Map<String, dynamic> json) {
  final rawItems = json['items'];
  if (rawItems is! List) {
    throw const FormatException('Saved routine has invalid exercises.');
  }

  final items = <PlannedEx>[];
  for (final rawItem in rawItems) {
    if (rawItem is! Map<String, dynamic>) {
      throw const FormatException('Saved routine has an invalid exercise.');
    }

    final id = rawItem['id'];
    final sets = rawItem['sets'];
    final reps = rawItem['reps'];
    final muscles = rawItem['targetMuscles'];
    final exerciseName = rawItem['exerciseName'];
    final equipment = rawItem['equipment'];
    final apiId = id is String && isApiExerciseRoutineId(id)
        ? apiExerciseIdFromRoutineId(id)
        : '';
    if (id is! String ||
        id.isEmpty ||
        (apiId.isEmpty && !exById.containsKey(id)) ||
        sets is! int ||
        sets < 1 ||
        reps is! int ||
        reps < 1 ||
        (muscles != null && muscles is! List) ||
        (exerciseName != null && exerciseName is! String) ||
        (equipment != null && equipment is! String)) {
      throw const FormatException('Saved routine has invalid exercise data.');
    }

    items.add(
      PlannedEx(
        id,
        sets,
        reps,
        exerciseName: exerciseName as String?,
        targetMuscles: muscles == null
            ? const []
            : List<String>.from(muscles.map((value) => value.toString())),
        equipment: equipment as String?,
      ),
    );
  }

  final id = json['id'];
  final name = json['name'];
  if (id is! String ||
      !isCustomRoutineId(id) ||
      name is! String ||
      name.trim().isEmpty ||
      items.isEmpty) {
    throw const FormatException('Saved custom routine is invalid.');
  }

  return Routine(
    id,
    name,
    items,
    description: json['description'] as String? ?? '',
  );
}

// ------------------------- WORKOUT SET -------------------------

class SetLog {
  double weight;
  int reps;
  bool done;

  SetLog(
    this.weight,
    this.reps, [
    this.done = false,
  ]);

  Map<String, dynamic> toJson() => {
        'weight': weight,
        'reps': reps,
        'done': done,
      };

  factory SetLog.fromJson(Map<String, dynamic> json) => SetLog(
        _jsonDouble(json['weight'], 0),
        _jsonInt(json['reps'], 0),
        json['done'] == true,
      );
}

// ------------------------- WORKOUT SESSION -------------------------

class Session {
  final String name;
  final DateTime date;
  final int seconds;
  final Map<String, List<SetLog>> logs;
  final Map<String, String> exerciseNames;

  const Session(
    this.name,
    this.date,
    this.seconds,
    this.logs, {
    this.exerciseNames = const {},
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'date': date.toIso8601String(),
        'seconds': seconds,
        'logs': {
          for (final entry in logs.entries)
            entry.key: entry.value.map((set) => set.toJson()).toList(),
        },
        'exerciseNames': exerciseNames,
      };

  factory Session.fromJson(Map<String, dynamic> json) {
    final rawDate = json['date'];
    final date = rawDate is DateTime
        ? rawDate
        : DateTime.tryParse(rawDate?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final rawLogs = _jsonObject(json['logs']);
    final logs = <String, List<SetLog>>{};
    for (final entry in rawLogs.entries) {
      if (entry.value is! List) continue;
      logs[entry.key] = [
        for (final rawSet in entry.value as List)
          if (_jsonObject(rawSet).isNotEmpty)
            SetLog.fromJson(_jsonObject(rawSet)),
      ];
    }

    final rawExerciseNames = _jsonObject(json['exerciseNames']);
    return Session(
      json['name']?.toString() ?? '',
      date,
      _jsonInt(json['seconds'], 0),
      logs,
      exerciseNames: {
        for (final entry in rawExerciseNames.entries)
          if (entry.value is String) entry.key: entry.value as String,
      },
    );
  }

  // Total recorded sets.
  int get sets => logs.values.fold(
        0,
        (total, list) => total + list.length,
      );

  // Successfully completed sets.
  int get completedSets =>
      logs.values.expand((list) => list).where((set) => set.done).length;

  // Completed training volume only.
  double get volume =>
      logs.values.expand((list) => list).where((set) => set.done).fold(
            0.0,
            (total, set) => total + (set.weight * set.reps),
          );

  // Number of exercises with at least one completed set.
  int get exerciseCount =>
      logs.values.where((sets) => sets.any((set) => set.done)).length;

  // Whether the session contains completed work.
  bool get hasCompletedWork => completedSets > 0;

  // Total number of exercises recorded in this session.
  int get plannedExerciseCount => logs.length;
}

// ------------------------- USER PROFILE -------------------------

class Profile {
  final String name;
  final String goal;
  final String level;
  final String trainingMode;

  final int age;
  final int days;

  final double heightCm;
  final double weightKg;

  final bool onboarded;

  const Profile({
    this.name = '',
    this.goal = 'Balanced Fitness',
    this.level = 'Beginner',
    this.trainingMode = 'Balanced Fitness',
    this.age = 25,
    this.days = 4,
    this.heightCm = 175,
    this.weightKg = 70,
    this.onboarded = false,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'goal': goal,
        'level': level,
        'trainingMode': trainingMode,
        'age': age,
        'days': days,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'onboarded': onboarded,
      };

  factory Profile.fromJson(Map<String, dynamic> json) {
    const defaults = Profile();
    return Profile(
      name: json['name'] is String ? json['name'] as String : defaults.name,
      goal: json['goal'] is String ? json['goal'] as String : defaults.goal,
      level: json['level'] is String ? json['level'] as String : defaults.level,
      trainingMode: json['trainingMode'] is String
          ? json['trainingMode'] as String
          : defaults.trainingMode,
      age: _jsonInt(json['age'], defaults.age),
      days: _jsonInt(json['days'], defaults.days),
      heightCm: _jsonDouble(json['heightCm'], defaults.heightCm),
      weightKg: _jsonDouble(json['weightKg'], defaults.weightKg),
      onboarded: json['onboarded'] is bool
          ? json['onboarded'] as bool
          : defaults.onboarded,
    );
  }

  Profile copyWith({
    String? name,
    String? goal,
    String? level,
    String? trainingMode,
    int? age,
    int? days,
    double? heightCm,
    double? weightKg,
    bool? onboarded,
  }) {
    return Profile(
      name: name ?? this.name,
      goal: goal ?? this.goal,
      level: level ?? this.level,
      trainingMode: trainingMode ?? this.trainingMode,
      age: age ?? this.age,
      days: days ?? this.days,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      onboarded: onboarded ?? this.onboarded,
    );
  }
}

// ============================================================
// EVOLVE — FITNESS CONFIGURATION
// ============================================================

// ------------------------- TRAINING MODES -------------------------

const trainingModes = [
  'Balanced Fitness',
  'Bodybuilding & Muscle Growth',
];

// ------------------------- FITNESS GOALS -------------------------

const goals = [
  'Balanced Fitness',
  'Build muscle',
  'Increase strength',
  'Lose body fat',
  'Improve overall fitness',
  'Improve endurance',
  'Maintain fitness',
];

// ------------------------- EXPERIENCE LEVELS -------------------------

const levels = [
  'Beginner',
  'Intermediate',
  'Advanced',
];

// ------------------------- MUSCLE GROUPS -------------------------

const muscles = [
  'Chest',
  'Back',
  'Shoulders',
  'Arms',
  'Legs',
  'Core',
  'Cardio',
];

// ------------------------- EQUIPMENT -------------------------

const equipmentTypes = [
  'Barbell',
  'Dumbbells',
  'Cable',
  'Machine',
  'Bodyweight',
  'Pull-up bar',
  'Treadmill',
];

// ============================================================
// EVOLVE — EXERCISE LIBRARY
// ============================================================

const exercises = <Exercise>[
  Exercise(
    'bench',
    'Barbell Bench Press',
    'Chest',
    ['Triceps', 'Shoulders'],
    'Barbell',
    'Intermediate',
    'Strength',
    '6–10',
    'Lie flat, grip slightly wider than shoulders, lower bar to mid-chest, press up.',
    'Bouncing the bar off the chest; flaring elbows too wide.',
  ),
  Exercise(
    'incdb',
    'Incline Dumbbell Press',
    'Chest',
    ['Shoulders', 'Triceps'],
    'Dumbbells',
    'Beginner',
    'Strength',
    '8–12',
    'Bench at 30°, press dumbbells up and slightly together.',
    'Bench angle too steep, turning it into a shoulder press.',
  ),
  Exercise(
    'ohp',
    'Shoulder Press',
    'Shoulders',
    ['Triceps'],
    'Dumbbells',
    'Beginner',
    'Strength',
    '8–12',
    'Press weights overhead from shoulder height without arching.',
    'Over-arching the lower back.',
  ),
  Exercise(
    'lat',
    'Lateral Raise',
    'Shoulders',
    [],
    'Dumbbells',
    'Beginner',
    'Isolation',
    '12–15',
    'Raise arms out to the sides to shoulder height with a slight elbow bend.',
    'Swinging with momentum.',
  ),
  Exercise(
    'pushdown',
    'Triceps Pushdown',
    'Arms',
    [],
    'Cable',
    'Beginner',
    'Isolation',
    '10–15',
    'Elbows pinned to sides, extend fully, control the return.',
    'Letting elbows drift forward.',
  ),
  Exercise(
    'row',
    'Barbell Row',
    'Back',
    ['Biceps'],
    'Barbell',
    'Intermediate',
    'Strength',
    '6–10',
    'Hinge at hips, pull bar to lower ribs, squeeze shoulder blades.',
    'Rounding the back; using too much body swing.',
  ),
  Exercise(
    'pulldown',
    'Lat Pulldown',
    'Back',
    ['Biceps'],
    'Cable',
    'Beginner',
    'Strength',
    '8–12',
    'Pull the bar to upper chest, driving elbows down.',
    'Leaning far back and yanking.',
  ),
  Exercise(
    'curl',
    'Dumbbell Curl',
    'Arms',
    ['Forearms'],
    'Dumbbells',
    'Beginner',
    'Isolation',
    '10–12',
    'Curl with elbows fixed at your sides, lower slowly.',
    'Swinging the torso.',
  ),
  Exercise(
    'facepull',
    'Face Pull',
    'Shoulders',
    ['Back'],
    'Cable',
    'Beginner',
    'Isolation',
    '12–15',
    'Pull rope toward your face, elbows high, rotate hands out.',
    'Going too heavy and losing form.',
  ),
  Exercise(
    'squat',
    'Barbell Squat',
    'Legs',
    ['Glutes', 'Core'],
    'Barbell',
    'Intermediate',
    'Strength',
    '5–8',
    'Bar on upper back, sit down between hips, drive up through mid-foot.',
    'Knees caving in; heels lifting.',
  ),
  Exercise(
    'rdl',
    'Romanian Deadlift',
    'Legs',
    ['Glutes', 'Back'],
    'Barbell',
    'Intermediate',
    'Strength',
    '8–10',
    'Soft knees, push hips back, lower bar along legs, stand tall.',
    'Rounding the back; bending knees too much.',
  ),
  Exercise(
    'legpress',
    'Leg Press',
    'Legs',
    ['Glutes'],
    'Machine',
    'Beginner',
    'Strength',
    '10–15',
    'Feet shoulder-width, lower under control, press without locking knees.',
    'Lifting hips off the seat.',
  ),
  Exercise(
    'calf',
    'Calf Raise',
    'Legs',
    [],
    'Machine',
    'Beginner',
    'Isolation',
    '12–20',
    'Full stretch at the bottom, pause at the top.',
    'Bouncing through reps.',
  ),
  Exercise(
    'plank',
    'Plank',
    'Core',
    ['Shoulders'],
    'Bodyweight',
    'Beginner',
    'Core',
    '30–60s',
    'Forearms down, body in a straight line, brace your core.',
    'Sagging hips.',
  ),
  Exercise(
    'hlr',
    'Hanging Leg Raise',
    'Core',
    ['Hip flexors'],
    'Pull-up bar',
    'Intermediate',
    'Core',
    '8–12',
    'Hang, raise legs with control, avoid swinging.',
    'Using momentum.',
  ),
  Exercise(
    'run',
    'Treadmill Run',
    'Cardio',
    ['Legs'],
    'Treadmill',
    'Beginner',
    'Cardio',
    '10–30 min',
    'Warm up, hold a steady conversational pace.',
    'Starting too fast.',
  ),
];

// ------------------------- EXERCISE LOOKUP -------------------------

final exById = {
  for (final exercise in exercises) exercise.id: exercise,
};

// ============================================================
// EVOLVE — WORKOUT TEMPLATES
// ============================================================

const seedRoutines = <Routine>[
  Routine(
    'push',
    'Push Day',
    [
      PlannedEx('bench', 4, 8),
      PlannedEx('incdb', 3, 10),
      PlannedEx('ohp', 3, 10),
      PlannedEx('lat', 3, 12),
      PlannedEx('pushdown', 3, 12),
    ],
    description: 'Chest, shoulders, and triceps with a press-first structure.',
  ),
  Routine(
    'pull',
    'Pull Day',
    [
      PlannedEx('row', 4, 8),
      PlannedEx('pulldown', 3, 10),
      PlannedEx('facepull', 3, 15),
      PlannedEx('curl', 3, 12),
    ],
    description: 'Build your back and biceps with rows, pulldowns, and curls.',
  ),
  Routine(
    'legs',
    'Leg Day',
    [
      PlannedEx('squat', 4, 6),
      PlannedEx('rdl', 3, 8),
      PlannedEx('legpress', 3, 12),
      PlannedEx('calf', 4, 15),
    ],
    description:
        'A balanced lower-body session for quads, hamstrings, and calves.',
  ),
  Routine(
    'upper-body',
    'Upper Body',
    [
      PlannedEx('bench', 4, 8),
      PlannedEx('row', 4, 8),
      PlannedEx('ohp', 3, 10),
      PlannedEx('pulldown', 3, 10),
      PlannedEx('curl', 3, 12),
      PlannedEx('pushdown', 3, 12),
    ],
    description: 'A complete push-and-pull session for the upper body.',
  ),
  Routine(
    'lower-body',
    'Lower Body',
    [
      PlannedEx('squat', 4, 6),
      PlannedEx('rdl', 3, 8),
      PlannedEx('legpress', 3, 12),
      PlannedEx('calf', 4, 15),
    ],
    description: 'Compound leg work followed by focused calf training.',
  ),
  Routine(
    'full-body',
    'Full Body',
    [
      PlannedEx('squat', 3, 8),
      PlannedEx('bench', 3, 8),
      PlannedEx('row', 3, 10),
      PlannedEx('rdl', 3, 10),
      PlannedEx('plank', 3, 30),
    ],
    description: 'Train the major movement patterns in one efficient session.',
  ),
  Routine(
    'chest-day',
    'Chest Day',
    [
      PlannedEx('bench', 4, 8),
      PlannedEx('incdb', 4, 10),
      PlannedEx('pushdown', 3, 12),
    ],
    description: 'Flat and incline pressing with a triceps finisher.',
  ),
  Routine(
    'back-day',
    'Back Day',
    [
      PlannedEx('row', 4, 8),
      PlannedEx('pulldown', 4, 10),
      PlannedEx('facepull', 3, 15),
      PlannedEx('curl', 3, 12),
    ],
    description: 'Horizontal and vertical pulls with rear-shoulder support.',
  ),
  Routine(
    'shoulder-day',
    'Shoulder Day',
    [
      PlannedEx('ohp', 4, 8),
      PlannedEx('lat', 4, 12),
      PlannedEx('facepull', 3, 15),
    ],
    description: 'Overhead pressing, lateral raises, and rear-delt work.',
  ),
  Routine(
    'arm-day',
    'Arm Day',
    [
      PlannedEx('curl', 4, 10),
      PlannedEx('pushdown', 4, 12),
      PlannedEx('row', 3, 10),
    ],
    description: 'Direct biceps and triceps training with a forearm challenge.',
  ),
  Routine(
    'core-day',
    'Core Day',
    [
      PlannedEx('plank', 4, 30),
      PlannedEx('hlr', 4, 10),
    ],
    description:
        'Brace and control your trunk through static and dynamic work.',
  ),
  Routine(
    'strength-day',
    'Strength Day',
    [
      PlannedEx('squat', 5, 5),
      PlannedEx('bench', 5, 5),
      PlannedEx('row', 4, 6),
      PlannedEx('ohp', 3, 6),
    ],
    description: 'Lower-rep compound lifts focused on progressive strength.',
  ),
  Routine(
    'hypertrophy-day',
    'Hypertrophy Day',
    [
      PlannedEx('incdb', 4, 10),
      PlannedEx('pulldown', 4, 10),
      PlannedEx('legpress', 4, 12),
      PlannedEx('lat', 3, 15),
      PlannedEx('curl', 3, 12),
      PlannedEx('pushdown', 3, 12),
    ],
    description: 'Moderate-rep compound and isolation work for muscle growth.',
  ),
  Routine(
    'cardio-day',
    'Cardio Day',
    [
      PlannedEx('run', 1, 20),
    ],
    description: 'A steady treadmill session; adjust duration to your fitness.',
  ),
  Routine(
    'glute-day',
    'Glute Day',
    [
      PlannedEx('squat', 4, 8),
      PlannedEx('rdl', 4, 10),
      PlannedEx('legpress', 3, 12),
    ],
    description: 'Squat, hinge, and press patterns that emphasize the glutes.',
  ),
  Routine(
    'push-pull-legs',
    'Push Pull Legs',
    [
      PlannedEx('bench', 3, 8),
      PlannedEx('ohp', 3, 10),
      PlannedEx('row', 3, 8),
      PlannedEx('pulldown', 3, 10),
      PlannedEx('squat', 3, 8),
      PlannedEx('rdl', 3, 10),
      PlannedEx('curl', 2, 12),
      PlannedEx('pushdown', 2, 12),
    ],
    description: 'A sample push, pull, and legs rotation in one template.',
  ),
];

// ============================================================
// EVOLVE — RIVERPOD STATE MANAGEMENT
// ============================================================

// ------------------------- PROFILE PROVIDER -------------------------

class ProfileN extends Notifier<Profile> {
  @override
  Profile build() => const Profile();

  void update(Profile profile) {
    state = profile;
  }
}

// ------------------------- ROUTINES PROVIDER -------------------------

class RoutinesN extends Notifier<List<Routine>> {
  static const _storageKey = 'evolve.custom_routines.v1';
  final Completer<void> _restored = Completer<void>();
  SharedPreferences? _preferences;
  bool _accountScopedStorage = false;
  Future<void> get ready => _restored.future;

  @override
  List<Routine> build() {
    unawaited(_restoreCustomRoutines());
    return seedRoutines;
  }

  void setAccountScopedStorage(bool enabled) {
    _accountScopedStorage = enabled;
  }

  Future<void> replaceAll(
    List<Routine> routines, {
    bool persistLocally = false,
  }) async {
    await _restored.future;
    if (persistLocally &&
        !_accountScopedStorage &&
        !await _persistCustomRoutines(routines)) {
      return;
    }
    state = List<Routine>.of(routines);
  }

  Future<bool> add(Routine routine) async {
    await _restored.future;
    if (!isCustomRoutineId(routine.id) ||
        routine.name.trim().isEmpty ||
        routine.items.isEmpty ||
        _hasDuplicateName(routine.name)) {
      return false;
    }

    if (state.any((item) => item.id == routine.id)) return false;

    final updated = [...state, routine];
    if (!_accountScopedStorage && !await _persistCustomRoutines(updated)) {
      return false;
    }
    state = updated;
    return true;
  }

  Future<bool> remove(String id) async {
    await _restored.future;
    if (!isCustomRoutineId(id)) return false;
    final updated =
        state.where((routine) => routine.id != id).toList(growable: false);
    if (updated.length == state.length) return false;
    if (!_accountScopedStorage && !await _persistCustomRoutines(updated)) {
      return false;
    }
    state = updated;
    return true;
  }

  Future<bool> updateRoutine(Routine updated) async {
    await _restored.future;
    if (!isCustomRoutineId(updated.id) ||
        updated.name.trim().isEmpty ||
        updated.items.isEmpty ||
        _hasDuplicateName(updated.name, exceptId: updated.id) ||
        !state.any((routine) => routine.id == updated.id)) {
      return false;
    }

    final nextState = [
      for (final routine in state)
        if (routine.id == updated.id) updated else routine,
    ];
    if (!_accountScopedStorage && !await _persistCustomRoutines(nextState)) {
      return false;
    }
    state = nextState;
    return true;
  }

  bool _hasDuplicateName(String name, {String? exceptId}) {
    final normalized = name.trim().toLowerCase();
    return state.any(
      (routine) =>
          routine.id != exceptId &&
          routine.name.trim().toLowerCase() == normalized,
    );
  }

  Future<void> _restoreCustomRoutines() async {
    try {
      _preferences = await SharedPreferences.getInstance();
      final saved = _preferences!.getString(_storageKey);
      if (saved == null || saved.isEmpty) return;

      final decoded = jsonDecode(saved);
      if (decoded is! List) {
        throw const FormatException('Saved custom routines are not a list.');
      }

      final restored = <Routine>[];
      for (final value in decoded) {
        try {
          if (value is! Map<String, dynamic>) {
            throw const FormatException('Saved routine is not an object.');
          }
          restored.add(routineFromJson(value));
        } on FormatException catch (error) {
          debugPrint('EVOLVE routine restore skipped an invalid entry: $error');
        }
      }

      final merged = [...state];
      for (final routine in restored) {
        final duplicate = merged.any(
          (existing) =>
              existing.id == routine.id ||
              existing.name.trim().toLowerCase() ==
                  routine.name.trim().toLowerCase(),
        );
        if (!duplicate) merged.add(routine);
      }
      state = merged;
    } on Exception catch (error, stackTrace) {
      debugPrint('EVOLVE custom routines could not be restored: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (!_restored.isCompleted) _restored.complete();
    }
  }

  Future<bool> _persistCustomRoutines(List<Routine> routines) async {
    await _restored.future;
    try {
      _preferences ??= await SharedPreferences.getInstance();
      final custom = routines.where((routine) => isCustomRoutineId(routine.id));
      final saved = await _preferences!.setString(
        _storageKey,
        jsonEncode(custom.map(routineToJson).toList()),
      );
      if (!saved) {
        debugPrint('EVOLVE custom routines were not saved to local storage.');
      }
      return saved;
    } on Exception catch (error, stackTrace) {
      debugPrint('EVOLVE custom routines could not be saved: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }
}

String newCustomRoutineId(Iterable<Routine> existing) {
  final ids = existing.map((routine) => routine.id).toSet();
  final random = math.Random.secure();
  String id;
  do {
    id = 'custom-${DateTime.now().microsecondsSinceEpoch}-'
        '${random.nextInt(1 << 32)}';
  } while (ids.contains(id));
  return id;
}

// ------------------------- HISTORY PROVIDER -------------------------

class HistoryN extends Notifier<List<Session>> {
  @override
  List<Session> build() => [];

  void replaceAll(List<Session> sessions) {
    state = List<Session>.of(sessions);
  }

  void add(Session session) {
    if (!session.hasCompletedWork) return;

    state = [session, ...state];
  }

  void clear() {
    state = [];
  }
}

// ------------------------- WEIGHT PROVIDER -------------------------

class WeightsN extends Notifier<List<double>> {
  @override
  List<double> build() => [];

  void replaceAll(List<double> weights) {
    state = weights
        .where((weight) => weight.isFinite && weight > 0 && weight <= 500)
        .toList(growable: false);
  }

  void add(double weight) {
    if (!weight.isFinite || weight <= 0 || weight > 500) return;

    state = [...state, weight];
  }

  void clear() {
    state = [];
  }
}

// ------------------------- PROVIDER DECLARATIONS -------------------------

final profileProvider = NotifierProvider<ProfileN, Profile>(
  ProfileN.new,
);

final routinesProvider = NotifierProvider<RoutinesN, List<Routine>>(
  RoutinesN.new,
);

final historyProvider = NotifierProvider<HistoryN, List<Session>>(
  HistoryN.new,
);

final weightsProvider = NotifierProvider<WeightsN, List<double>>(
  WeightsN.new,
);

// ============================================================
// EVOLVE — WORKOUT ENGINE
// ============================================================

// ------------------------- ONE REP MAX -------------------------

/// Epley formula:
/// 1RM = Weight × (1 + Reps / 30)
double oneRm(double weight, int reps) {
  if (!weight.isFinite || weight <= 0 || reps <= 0) return 0;

  return weight * (1 + reps / 30);
}

// ------------------------- PERSONAL RECORDS -------------------------

Map<String, double> bestOneRms(List<Session> history) {
  final records = <String, double>{};

  for (final session in history) {
    session.logs.forEach((exerciseId, sets) {
      for (final set in sets) {
        if (!set.done || set.weight <= 0 || set.reps <= 0) {
          continue;
        }

        final estimated = oneRm(set.weight, set.reps);

        if (estimated > (records[exerciseId] ?? 0)) {
          records[exerciseId] = estimated;
        }
      }
    });
  }

  return records;
}

// ------------------------- LAST PERFORMANCE -------------------------

/// Returns the most recent logged sets for an exercise.
List<SetLog>? lastPerformance(
  List<Session> history,
  String exerciseId,
) {
  for (final session in history) {
    final sets = session.logs[exerciseId];

    if (sets != null && sets.isNotEmpty) {
      return sets;
    }
  }

  return null;
}

// ------------------------- WORKOUT STREAK -------------------------

int streak(List<Session> history) {
  final days = history
      .where((session) => session.hasCompletedWork)
      .map(
        (session) => DateTime(
          session.date.year,
          session.date.month,
          session.date.day,
        ),
      )
      .toSet();

  final now = DateTime.now();

  var day = DateTime(
    now.year,
    now.month,
    now.day,
  );

  // If no workout today, check yesterday.
  if (!days.contains(day)) {
    day = day.subtract(const Duration(days: 1));
  }

  var count = 0;

  while (days.contains(day)) {
    count++;
    day = day.subtract(const Duration(days: 1));
  }

  return count;
}

// ------------------------- WORKOUT STATISTICS -------------------------

int totalWorkouts(List<Session> history) {
  return history.where((session) => session.hasCompletedWork).length;
}

double totalVolume(List<Session> history) {
  return history.fold(
    0.0,
    (total, session) => total + session.volume,
  );
}

int totalCompletedSets(List<Session> history) {
  return history.fold(
    0,
    (total, session) => total + session.completedSets,
  );
}

int totalTrainingSeconds(List<Session> history) {
  return history.fold(
    0,
    (total, session) => total + session.seconds,
  );
}

// ------------------------- FORMATTING HELPERS -------------------------

String fmtKg(double value) {
  if (!value.isFinite) return '0';

  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);
}

String fmtMin(int seconds) {
  final minutes = (seconds / 60).round();
  return '$minutes min';
}

// ============================================================
// EVOLVE — EXERCISEDB API
// ============================================================

/// Thrown when ExerciseDB cannot be reached or refuses a request.
class ExerciseApiException implements Exception {
  final String message;
  final int? statusCode;

  /// Whether trying again later can reasonably succeed.
  final bool retryable;

  const ExerciseApiException(
    this.message, {
    this.statusCode,
    this.retryable = false,
  });

  bool get isRateLimited => statusCode == 429;

  @override
  String toString() => message;
}

/// Lets only a few requests run at once, spaced apart.
///
/// The free ExerciseDB server is documented as strictly rate limited, and the
/// Workouts screen can ask for a dozen demonstrations at the same moment.
class _RequestQueue {
  static const int maxConcurrent = 1;
  static const Duration minGap = Duration(milliseconds: 750);

  int _running = 0;
  DateTime _lastStart = DateTime.fromMillisecondsSinceEpoch(0);
  final List<Completer<void>> _waiting = [];

  Future<T> run<T>(Future<T> Function() task) async {
    await _acquire();

    try {
      return await task();
    } finally {
      _release();
    }
  }

  Future<void> _acquire() async {
    if (_running < maxConcurrent) {
      _running++;
    } else {
      final completer = Completer<void>();
      _waiting.add(completer);
      await completer.future; // The slot is handed over by _release().
    }

    final wait = minGap - DateTime.now().difference(_lastStart);

    if (wait > Duration.zero) {
      await Future<void>.delayed(wait);
    }

    _lastStart = DateTime.now();
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else {
      _running--;
    }
  }
}

class ExerciseApi {
  static const String baseUrl = 'https://oss.exercisedb.dev/api/v1';

  static const int _maxAttempts = 4;

  /// Page size requested from the server. If the server rejects `limit`,
  /// the API falls back to its default page size.
  static const int pageSize = 25;

  final http.Client _client;
  final _RequestQueue _queue = _RequestQueue();

  bool _limitSupported = true;

  /// Search results are cached for the lifetime of the app, so the same
  /// query is never sent twice.
  final Map<String, Future<List<ApiExercise>>> _searchCache = {};
  final Map<String, Future<ApiExercise>> _exerciseCache = {};

  ExerciseApi({http.Client? client}) : _client = client ?? http.Client();

  // ----------------------------------------------------------
  // Shared request helper: throttled, with retry + backoff.
  // ----------------------------------------------------------
  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    ExerciseApiException? lastError;

    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      try {
        final response = await _queue.run(
          () => _client.get(uri, headers: const {
            'Accept': 'application/json'
          }).timeout(const Duration(seconds: 15)),
        );

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);

          if (decoded is! Map<String, dynamic>) {
            throw const ExerciseApiException(
              'ExerciseDB returned an unexpected response.',
            );
          }

          if (decoded['success'] == false) {
            throw const ExerciseApiException(
              'ExerciseDB returned an unsuccessful response.',
            );
          }

          return decoded;
        }

        // Rate limited or temporary server trouble: wait, then try again.
        if (response.statusCode == 429 || response.statusCode >= 500) {
          lastError = ExerciseApiException(
            response.statusCode == 429
                ? 'ExerciseDB is busy right now (rate limit).'
                : 'ExerciseDB is having trouble (${response.statusCode}).',
            statusCode: response.statusCode,
            retryable: true,
          );

          final retryAfter =
              int.tryParse(response.headers['retry-after'] ?? '');

          await _backoff(attempt, retryAfterSeconds: retryAfter);
          continue;
        }

        // 4xx other than 429: trying again will not help.
        throw ExerciseApiException(
          'ExerciseDB request failed (${response.statusCode}).',
          statusCode: response.statusCode,
        );
      } on ExerciseApiException catch (e) {
        if (!e.retryable) rethrow;
        lastError = e;
      } on TimeoutException {
        lastError = const ExerciseApiException(
          'ExerciseDB request timed out. Please try again.',
          retryable: true,
        );
        await _backoff(attempt);
      } on http.ClientException {
        lastError = const ExerciseApiException(
          'Could not reach ExerciseDB. Check your connection.',
          retryable: true,
        );
        await _backoff(attempt);
      } on FormatException {
        throw const ExerciseApiException(
          'ExerciseDB returned invalid JSON.',
        );
      }
    }

    throw lastError ??
        const ExerciseApiException(
          'Could not reach ExerciseDB.',
          retryable: true,
        );
  }

  Future<void> _backoff(int attempt, {int? retryAfterSeconds}) async {
    if (attempt >= _maxAttempts - 1) return;

    final delay = retryAfterSeconds != null && retryAfterSeconds > 0
        ? Duration(seconds: retryAfterSeconds.clamp(1, 8).toInt())
        : Duration(milliseconds: 600 * (1 << attempt)); // 0.6s, 1.2s, 2.4s

    await Future<void>.delayed(delay);
  }

  // Fetch one page of exercises. The API's `after` value is the cursor.
  Future<ApiExercisePage> fetchExercisePage({
    String? cursor,
  }) async {
    Future<ApiExercisePage> request(bool withLimit) async {
      final params = <String, String>{};

      if (withLimit) params['limit'] = '$pageSize';

      if (cursor != null && cursor.isNotEmpty) {
        params['after'] = cursor;
      }

      final uri = Uri.parse('$baseUrl/exercises').replace(
        queryParameters: params.isEmpty ? null : params,
      );

      return ApiExercisePage.fromJson(await _getJson(uri));
    }

    if (!_limitSupported) return request(false);

    try {
      return await request(true);
    } on ExerciseApiException catch (e) {
      final code = e.statusCode;

      if (code == 400 || code == 422) {
        _limitSupported = false;
        return request(false);
      }

      rethrow;
    }
  }

  // Search the ExerciseDB database (cached per query).
  Future<List<ApiExercise>> searchExercises(String query) {
    final trimmedQuery = query.trim();

    if (trimmedQuery.isEmpty) return Future.value(<ApiExercise>[]);

    final key = trimmedQuery.toLowerCase();

    return _searchCache.putIfAbsent(key, () async {
      try {
        final uri = Uri.parse('$baseUrl/exercises/search').replace(
          queryParameters: {'search': trimmedQuery},
        );

        final result = await _getJson(uri);
        final data = result['data'];

        if (data is! List) return <ApiExercise>[];

        return data
            .whereType<Map<String, dynamic>>()
            .map(ApiExercise.fromJson)
            .toList();
      } catch (_) {
        // Never cache a failure - the next attempt must hit the network.
        _searchCache.remove(key);
        rethrow;
      }
    });
  }

  // Fetch one exercise by its ExerciseDB ID.
  Future<ApiExercise> fetchExerciseById(String id) {
    final exerciseId = id.trim();
    if (exerciseId.isEmpty) {
      return Future<ApiExercise>.error(
        const ExerciseApiException('ExerciseDB exercise ID cannot be empty.'),
      );
    }

    return _exerciseCache.putIfAbsent(exerciseId, () async {
      try {
        final uri = Uri.parse(
          '$baseUrl/exercises/${Uri.encodeComponent(exerciseId)}',
        );
        final result = await _getJson(uri);
        final data = result['data'];
        if (data is! Map<String, dynamic>) {
          throw const ExerciseApiException(
            'ExerciseDB returned an invalid exercise.',
          );
        }
        return ApiExercise.fromJson(data);
      } catch (_) {
        _exerciseCache.remove(exerciseId);
        rethrow;
      }
    });
  }

  void close() {
    _client.close();
  }
}

// ============================================================
// EXERCISE API PROVIDERS
// ============================================================

final exerciseApiProvider = Provider<ExerciseApi>((ref) {
  final api = ExerciseApi();

  ref.onDispose(api.close);

  return api;
});

// Original first-page provider.
// Kept for compatibility with existing screens.
final apiExercisesProvider = FutureProvider<ApiExercisePage>((ref) async {
  return ref.read(exerciseApiProvider).fetchExercisePage();
});

// ============================================================
// PAGINATED EXERCISE CATALOG
// ============================================================

class ApiExerciseCatalogState {
  final List<ApiExercise> exercises;
  final int total;
  final bool hasNextPage;
  final String? nextCursor;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;

  // Search
  final String searchQuery;
  final List<ApiExercise> searchResults;
  final bool isSearching;
  final String? searchError;

  const ApiExerciseCatalogState({
    this.exercises = const [],
    this.total = 0,
    this.hasNextPage = true,
    this.nextCursor,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
    this.searchQuery = '',
    this.searchResults = const [],
    this.isSearching = false,
    this.searchError,
  });

  ApiExerciseCatalogState copyWith({
    List<ApiExercise>? exercises,
    int? total,
    bool? hasNextPage,
    String? nextCursor,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
    String? searchQuery,
    List<ApiExercise>? searchResults,
    bool? isSearching,
    String? searchError,
    bool clearError = false,
    bool clearSearchError = false,
    bool clearCursor = false,
  }) {
    return ApiExerciseCatalogState(
      exercises: exercises ?? this.exercises,
      total: total ?? this.total,
      hasNextPage: hasNextPage ?? this.hasNextPage,
      nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: clearError ? null : (error ?? this.error),
      searchQuery: searchQuery ?? this.searchQuery,
      searchResults: searchResults ?? this.searchResults,
      isSearching: isSearching ?? this.isSearching,
      searchError: clearSearchError ? null : (searchError ?? this.searchError),
    );
  }
}

/// Paginated + searchable ExerciseDB catalog.
///
/// Built on [Notifier] (like the rest of EVOLVE's providers) so it works
/// on both Riverpod 2.x and 3.x.
class ApiExerciseCatalogN extends Notifier<ApiExerciseCatalogState> {
  /// Incremented on every search so slow, outdated responses are ignored.
  int _searchToken = 0;
  final Set<String> _completedCursors = <String>{};
  bool _cursorRecoveryRequired = false;

  ExerciseApi get _api => ref.read(exerciseApiProvider);

  @override
  ApiExerciseCatalogState build() {
    // Kick off the first page as soon as the provider is first used.
    Future.microtask(loadFirstPage);
    return const ApiExerciseCatalogState();
  }

  // Load the first page.
  Future<void> loadFirstPage() async {
    if (state.isLoading) return;

    _completedCursors.clear();
    _cursorRecoveryRequired = false;
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final page = await _api.fetchExercisePage();
      final items = _removeDuplicates(page.exercises);

      state = state.copyWith(
        exercises: items,
        total: page.total,
        hasNextPage: page.hasNextPage,
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null || page.nextCursor!.isEmpty,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  // Load the next page and preserve existing exercises.
  Future<void> loadNextPage() async {
    if (state.isLoading || state.isLoadingMore || !state.hasNextPage) return;

    final cursor = state.nextCursor;
    final loaded = state.exercises.length;

    if (cursor == null || cursor.isEmpty) {
      _cursorRecoveryRequired = true;
      state = state.copyWith(
        error: 'ExerciseDB did not provide the next-page cursor.',
      );
      return;
    }

    if (_completedCursors.contains(cursor)) {
      _cursorRecoveryRequired = true;
      state = state.copyWith(
        error: 'ExerciseDB repeated a pagination cursor. Refresh to continue.',
      );
      return;
    }

    state = state.copyWith(isLoadingMore: true, clearError: true);

    try {
      final page = await _api.fetchExercisePage(
        cursor: cursor,
      );

      _completedCursors.add(cursor);
      final merged = _removeDuplicates([...state.exercises, ...page.exercises]);
      final added = merged.length - loaded;
      final total = page.total > 0 ? page.total : state.total;

      final nextCursorRepeats = page.nextCursor != null &&
          _completedCursors.contains(page.nextCursor);
      if (page.hasNextPage && (added == 0 || nextCursorRepeats)) {
        _cursorRecoveryRequired = true;
        state = state.copyWith(
          exercises: merged,
          total: total,
          hasNextPage: true,
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null || page.nextCursor!.isEmpty,
          isLoadingMore: false,
          error: 'ExerciseDB pagination did not advance. Refresh to continue.',
        );
        return;
      }

      state = state.copyWith(
        exercises: merged,
        total: total,
        hasNextPage: page.hasNextPage,
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null || page.nextCursor!.isEmpty,
        isLoadingMore: false,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(isLoadingMore: false, error: e.toString());
    }
  }

  /// Retry a failed page with its cursor, or restart if the cursor chain
  /// itself was inconsistent.
  Future<void> retryNextPage() async {
    if (_cursorRecoveryRequired) {
      await refresh();
      return;
    }
    await loadNextPage();
  }

  // Search the full API search endpoint.
  Future<void> search(String query) async {
    final trimmed = query.trim();

    if (trimmed.isEmpty) {
      clearSearch();
      return;
    }

    final token = ++_searchToken;

    state = state.copyWith(
      searchQuery: trimmed,
      isSearching: true,
      searchResults: const [],
      clearSearchError: true,
    );

    try {
      final results = await _api.searchExercises(trimmed);

      // A newer search started while this one was running.
      if (token != _searchToken) return;

      state = state.copyWith(
        searchResults: _removeDuplicates(results),
        isSearching: false,
        clearSearchError: true,
      );
    } catch (e) {
      if (token != _searchToken) return;

      state = state.copyWith(isSearching: false, searchError: e.toString());
    }
  }

  void clearSearch() {
    _searchToken++;

    state = state.copyWith(
      searchQuery: '',
      searchResults: const [],
      isSearching: false,
      clearSearchError: true,
    );
  }

  // Prevent duplicate exercises across pages.
  List<ApiExercise> _removeDuplicates(List<ApiExercise> items) {
    final seen = <String>{};
    final result = <ApiExercise>[];

    for (final exercise in items) {
      if (exercise.id.isEmpty) continue;

      if (seen.add(exercise.id)) {
        result.add(exercise);
      }
    }

    return result;
  }

  Future<void> refresh() async {
    _searchToken++;
    _completedCursors.clear();
    _cursorRecoveryRequired = false;
    state = const ApiExerciseCatalogState();
    await loadFirstPage();
  }
}

// Paginated catalog provider.
final apiExerciseCatalogProvider =
    NotifierProvider<ApiExerciseCatalogN, ApiExerciseCatalogState>(
  ApiExerciseCatalogN.new,
);
