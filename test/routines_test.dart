import 'package:evolve/core/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the built-in routine library contains 16 valid unique routines', () {
    expect(seedRoutines, hasLength(16));
    expect(seedRoutines.map((routine) => routine.id).toSet(), hasLength(16));
    expect(
      seedRoutines.map((routine) => routine.name).toSet(),
      containsAll([
        'Push Day',
        'Pull Day',
        'Leg Day',
        'Upper Body',
        'Lower Body',
        'Full Body',
        'Chest Day',
        'Back Day',
        'Shoulder Day',
        'Arm Day',
        'Core Day',
        'Strength Day',
        'Hypertrophy Day',
        'Cardio Day',
        'Glute Day',
        'Push Pull Legs',
      ]),
    );

    final exerciseIds = exercises.map((exercise) => exercise.id).toSet();
    for (final routine in seedRoutines) {
      expect(routine.items, isNotEmpty, reason: routine.name);
      expect(routine.description, isNotEmpty, reason: routine.name);
      for (final item in routine.items) {
        expect(exerciseIds, contains(item.id), reason: routine.name);
        expect(item.sets, greaterThan(0), reason: routine.name);
        expect(item.reps, greaterThan(0), reason: routine.name);
      }
    }
  });

  test('custom API routines can be edited, restored, and removed', () async {
    SharedPreferences.setMockInitialValues({});
    final first = ProviderContainer();
    final firstNotifier = first.read(routinesProvider.notifier);
    await firstNotifier.ready;

    final routineId = newCustomRoutineId(first.read(routinesProvider));
    final routine = Routine(
      routineId,
      'API-backed routine',
      [
        PlannedEx(
          apiExerciseRoutineId('exercise-db-id'),
          3,
          10,
          exerciseName: 'Saved API exercise',
          targetMuscles: const ['pectorals'],
          equipment: 'barbell',
        ),
      ],
      description: 'Persisted custom plan.',
    );
    expect(await firstNotifier.add(routine), isTrue);

    final edited = Routine(
      routine.id,
      routine.name,
      [
        PlannedEx(
          routine.items.single.id,
          4,
          8,
          exerciseName: 'Saved API exercise',
          targetMuscles: const ['pectorals'],
          equipment: 'barbell',
        ),
      ],
      description: 'Updated plan.',
    );
    expect(await firstNotifier.updateRoutine(edited), isTrue);
    first.dispose();

    final reopened = ProviderContainer();
    addTearDown(reopened.dispose);
    final reopenedNotifier = reopened.read(routinesProvider.notifier);
    await reopenedNotifier.ready;
    final restored = reopened
        .read(routinesProvider)
        .singleWhere((item) => item.id == routine.id);
    expect(restored.description, 'Updated plan.');
    expect(restored.items.single.sets, 4);
    expect(restored.items.single.reps, 8);
    expect(restored.items.single.id, apiExerciseRoutineId('exercise-db-id'));

    await reopenedNotifier.remove(routine.id);
    final afterRemoval = ProviderContainer();
    addTearDown(afterRemoval.dispose);
    await afterRemoval.read(routinesProvider.notifier).ready;
    expect(
      afterRemoval.read(routinesProvider).any((item) => item.id == routine.id),
      isFalse,
    );
  });

  test('account-scoped routines are not written to the guest routine cache',
      () async {
    SharedPreferences.setMockInitialValues({});
    final signedIn = ProviderContainer();
    final signedInNotifier = signedIn.read(routinesProvider.notifier);
    await signedInNotifier.ready;
    signedInNotifier.setAccountScopedStorage(true);

    final routine = Routine(
      newCustomRoutineId(signedIn.read(routinesProvider)),
      'Private account routine',
      const [PlannedEx('bench', 3, 8)],
    );
    expect(await signedInNotifier.add(routine), isTrue);
    signedIn.dispose();

    final guest = ProviderContainer();
    addTearDown(guest.dispose);
    final guestNotifier = guest.read(routinesProvider.notifier);
    await guestNotifier.ready;
    expect(
      guest.read(routinesProvider).any((item) => item.id == routine.id),
      isFalse,
    );
  });
}
