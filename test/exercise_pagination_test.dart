import 'dart:convert';

import 'package:evolve/core/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('loads three cursor pages and keeps unique exercises', () async {
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);

      final response = switch (request.url.queryParameters['after']) {
        null => _page(['e1', 'e2'], nextCursor: 'e2'),
        'e2' => _page(['e2', 'e3'], nextCursor: 'e3'),
        'e3' => _page(['e3', 'e4'], hasNextPage: false),
        _ => throw StateError('Unexpected cursor'),
      };

      return http.Response(jsonEncode(response), 200);
    });
    final api = ExerciseApi(client: client);
    final container = ProviderContainer(
      overrides: [exerciseApiProvider.overrideWithValue(api)],
    );
    addTearDown(() {
      container.dispose();
      api.close();
    });

    final notifier = container.read(apiExerciseCatalogProvider.notifier);

    await notifier.loadFirstPage();
    expect(container.read(apiExerciseCatalogProvider).exercises, hasLength(2));

    await notifier.loadNextPage();
    expect(container.read(apiExerciseCatalogProvider).exercises, hasLength(3));

    await notifier.loadNextPage();
    final catalog = container.read(apiExerciseCatalogProvider);
    expect(catalog.exercises.map((exercise) => exercise.id).toList(),
        ['e1', 'e2', 'e3', 'e4']);
    expect(catalog.total, 4);
    expect(catalog.hasNextPage, isFalse);

    expect(requests, hasLength(3));
    expect(requests[0].queryParameters['limit'], '${ExerciseApi.pageSize}');
    expect(requests[0].queryParameters.containsKey('after'), isFalse);
    expect(requests[1].queryParameters['after'], 'e2');
    expect(requests[2].queryParameters['after'], 'e3');
    expect(requests.every((uri) => !uri.queryParameters.containsKey('offset')),
        isTrue);
  });

  test('failed pages can be retried without losing their cursor', () async {
    final requests = <Uri>[];
    var pageAttempts = 0;
    final client = MockClient((request) async {
      requests.add(request.url);

      if (request.url.queryParameters['after'] == null) {
        return http.Response(
          jsonEncode(_page(['e1'], nextCursor: 'e1')),
          200,
        );
      }

      pageAttempts++;
      if (pageAttempts == 1) return http.Response('', 404);

      return http.Response(
        jsonEncode(_page(['e2'], hasNextPage: false)),
        200,
      );
    });
    final api = ExerciseApi(client: client);
    final container = ProviderContainer(
      overrides: [exerciseApiProvider.overrideWithValue(api)],
    );
    addTearDown(() {
      container.dispose();
      api.close();
    });

    final notifier = container.read(apiExerciseCatalogProvider.notifier);
    await notifier.loadFirstPage();

    await Future.wait([
      notifier.loadNextPage(),
      notifier.loadNextPage(),
    ]);
    expect(requests, hasLength(2));
    expect(container.read(apiExerciseCatalogProvider).error, contains('404'));

    await notifier.retryNextPage();
    expect(
      container.read(apiExerciseCatalogProvider).exercises
          .map((exercise) => exercise.id),
      ['e1', 'e2'],
    );
    expect(requests, hasLength(3));
    expect(requests[1].queryParameters['after'], 'e1');
    expect(requests[2].queryParameters['after'], 'e1');
  });

  test('a repeated page reports an error instead of showing the end', () async {
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      return http.Response(
        jsonEncode(_page(['e1'], nextCursor: 'e1')),
        200,
      );
    });
    final api = ExerciseApi(client: client);
    final container = ProviderContainer(
      overrides: [exerciseApiProvider.overrideWithValue(api)],
    );
    addTearDown(() {
      container.dispose();
      api.close();
    });

    final notifier = container.read(apiExerciseCatalogProvider.notifier);
    await notifier.loadFirstPage();
    await notifier.loadNextPage();

    var catalog = container.read(apiExerciseCatalogProvider);
    expect(catalog.hasNextPage, isTrue);
    expect(catalog.error, contains('did not advance'));

    await notifier.loadNextPage();
    expect(requests, hasLength(2));

    await notifier.retryNextPage();
    catalog = container.read(apiExerciseCatalogProvider);
    expect(requests, hasLength(3));
    expect(requests.last.queryParameters.containsKey('after'), isFalse);
    expect(catalog.error, isNull);
    expect(catalog.hasNextPage, isTrue);
  });
}

Map<String, dynamic> _page(
  List<String> ids, {
  String? nextCursor,
  bool hasNextPage = true,
}) {
  return {
    'success': true,
    'meta': {
      'total': 4,
      'hasNextPage': hasNextPage,
      'hasPreviousPage': ids.first != 'e1',
      if (nextCursor != null) 'nextCursor': nextCursor,
    },
    'data': [
      for (final id in ids)
        {
          'exerciseId': id,
          'name': 'Exercise $id',
          'gifUrl': '',
          'bodyParts': <String>[],
          'equipments': <String>[],
          'targetMuscles': <String>[],
          'secondaryMuscles': <String>[],
          'instructions': <String>[],
        },
    ],
  };
}
