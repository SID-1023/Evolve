import 'dart:convert';

import 'package:evolve/core/data.dart';
import 'package:evolve/core/exercise_demo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('live lookup resolves prefixed ExerciseDB IDs directly', () async {
    final requests = <Uri>[];
    final api = ExerciseApi(
      client: MockClient((request) async {
        requests.add(request.url);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'exerciseId': 'catalog-only-id',
              'name': 'Catalog-only exercise',
              'gifUrl': 'https://static.exercisedb.dev/media/move.gif',
              'bodyParts': ['chest'],
              'equipments': ['barbell'],
              'targetMuscles': ['pectorals'],
              'secondaryMuscles': ['triceps'],
              'instructions': ['Press with control.'],
            },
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

    final exercise = await container.read(
        liveApiExerciseProvider(apiExerciseRoutineId('catalog-only-id'))
            .future);

    expect(exercise?.name, 'Catalog-only exercise');
    expect(exercise?.targetMuscles, ['pectorals']);
    expect(requests, hasLength(1));
    expect(requests.single.path, endsWith('/exercises/catalog-only-id'));
  });

  test('demo lookup uses ExerciseDB search parameter and returns its GIF',
      () async {
    final requests = <Uri>[];
    final api = ExerciseApi(
      client: MockClient((request) async {
        requests.add(request.url);
        final name = request.url.queryParameters['search'] == 'barbell squat'
            ? 'barbell squat (on knees)'
            : 'barbell full squat';
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {
                'exerciseId': 'squat-demo',
                'name': name,
                'gifUrl': 'https://static.exercisedb.dev/media/squat-demo.gif',
              },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);

    final exercise = exById['squat'];
    expect(exercise, isNotNull);

    final demo = await findExerciseDemo(api, exercise!);

    expect(demo?.name, 'barbell full squat');
    expect(demo?.id, 'squat-demo');
    expect(demo?.gifUrl, 'https://static.exercisedb.dev/media/squat-demo.gif');
    expect(requests, hasLength(2));
    expect(requests.first.queryParameters['search'], 'barbell squat');
    expect(requests.last.queryParameters['search'], 'barbell full squat');
    expect(
      requests.every((uri) => !uri.queryParameters.containsKey('q')),
      isTrue,
    );
  });
}
