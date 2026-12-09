import 'dart:convert';

import 'package:evolve/core/data.dart';
import 'package:evolve/screens/workouts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('custom creator selects API exercises and saves per-item targets',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = ExerciseApi(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'meta': {
              'total': 2,
              'hasNextPage': false,
              'hasPreviousPage': false,
            },
            'data': [
              _apiExercise('catalog-alpha', 'Catalog Alpha'),
              _apiExercise('catalog-beta', 'Catalog Beta'),
            ],
          }),
          200,
        );
      }),
    );
    final container = ProviderContainer(
      overrides: [exerciseApiProvider.overrideWithValue(api)],
    );
    addTearDown(() {
      container.dispose();
      api.close();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WorkoutsScreen()),
      ),
    );
    await tester.tap(find.text('COMPOSE'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'API routine',
    );
    await tester.tap(find.text('Catalog Alpha'));
    await tester.pump();
    await tester.tap(find.text('Catalog Beta'));
    await tester.pump();

    await tester.tap(find.byTooltip('Increase Sets for Catalog Alpha'));
    await tester.pump();
    await tester.tap(find.byTooltip('Increase Reps for Catalog Alpha'));
    await tester.pump();

    await tester.tap(find.text('SAVE ROUTINE (2)'));
    await tester.pumpAndSettle();

    final routine = container
        .read(routinesProvider)
        .singleWhere((item) => item.name == 'API routine');
    expect(routine.id, startsWith('custom-'));
    expect(
      routine.items.map((item) => item.id).toList(),
      [
        apiExerciseRoutineId('catalog-alpha'),
        apiExerciseRoutineId('catalog-beta'),
      ],
    );
    expect(routine.items.first.sets, 4);
    expect(routine.items.first.reps, 11);
  });
}

Map<String, dynamic> _apiExercise(String id, String name) => {
      'exerciseId': id,
      'name': name,
      'gifUrl': '',
      'bodyParts': ['chest'],
      'equipments': ['barbell'],
      'targetMuscles': ['pectorals'],
      'secondaryMuscles': ['triceps'],
      'instructions': [],
    };
