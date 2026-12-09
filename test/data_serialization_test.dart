import 'package:evolve/core/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('profile serialization preserves onboarding and defaults old fields',
      () {
    const profile = Profile(
      name: 'Taylor',
      goal: 'Build muscle',
      level: 'Intermediate',
      trainingMode: 'Bodybuilding & Muscle Growth',
      age: 31,
      days: 5,
      heightCm: 168,
      weightKg: 64.5,
      onboarded: true,
    );

    expect(Profile.fromJson(profile.toJson()).toJson(), profile.toJson());
    expect(
      Profile.fromJson({'name': 'Taylor'}).toJson(),
      const Profile(name: 'Taylor').toJson(),
    );
  });

  test('session serialization preserves nested set logs', () {
    final date = DateTime.utc(2025, 4, 12, 9, 30);
    final session = Session(
      'Push Day',
      date,
      900,
      {
        'bench': [SetLog(72.5, 8, true), SetLog(60, 10)],
      },
      exerciseNames: const {'bench': 'Bench Press'},
    );

    final restored = Session.fromJson(session.toJson());
    expect(restored.name, session.name);
    expect(restored.date, date);
    expect(restored.seconds, 900);
    expect(restored.exerciseNames, session.exerciseNames);
    expect(restored.logs['bench']!.map((set) => set.toJson()), [
      {'weight': 72.5, 'reps': 8, 'done': true},
      {'weight': 60.0, 'reps': 10, 'done': false},
    ]);

    final oldSession = Session.fromJson({'name': 'Old session'});
    expect(oldSession.seconds, 0);
    expect(oldSession.logs, isEmpty);
  });

  test('routine serialization handles API exercises and optional old fields',
      () {
    final routine = Routine(
      'custom-upper',
      'Upper Body',
      [
        PlannedEx(
          apiExerciseRoutineId('db-42'),
          3,
          12,
          exerciseName: 'Saved API row',
          targetMuscles: const ['back'],
          equipment: 'cable',
        ),
      ],
      description: 'Custom plan',
    );

    final restored = Routine.fromJson(routine.toJson());
    expect(restored.toJson(), routine.toJson());

    final oldRoutine = Routine.fromJson({
      'id': 'custom-old',
      'name': 'Old plan',
      'items': [
        {'id': 'bench'},
      ],
    });
    expect(oldRoutine.description, '');
    expect(oldRoutine.items.single.sets, 1);
    expect(oldRoutine.items.single.reps, 1);
    expect(oldRoutine.items.single.targetMuscles, isEmpty);
  });

  test('weight entries serialize as safe numeric JSON values', () {
    expect(weightEntryToJson(72.5), 72.5);
    expect(weightEntryFromJson(72.5), 72.5);
    expect(weightEntryFromJson('invalid'), isNull);
    expect(weightEntryFromJson(501), isNull);
  });
}
