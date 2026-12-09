import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:evolve/core/exercise_gif.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    PaintingBinding.instance.imageCache.clear();
  });

  test('retries temporary HTTP and network errors but not permanent errors',
      () {
    expect(_statusError(408), isRetryableGifError);
    expect(_statusError(429), isRetryableGifError);
    expect(_statusError(503), isRetryableGifError);
    expect(isRetryableGifError(_statusError(403)), isFalse);
    expect(isRetryableGifError(_statusError(404)), isFalse);
    expect(
      isRetryableGifError(Exception('SocketException: Connection reset')),
      isTrue,
    );
    expect(
      isRetryableGifError(Exception('ImageCodecException: invalid data')),
      isFalse,
    );
    expect(exerciseGifRetryDelay(1), const Duration(milliseconds: 800));
    expect(exerciseGifRetryDelay(2), const Duration(milliseconds: 1600));
    expect(exerciseGifRetryDelay(3), const Duration(milliseconds: 3200));
  });

  testWidgets('automatically retries a temporary GIF failure', (tester) async {
    final provider = _TestGifProvider(failures: [503]);
    await tester.pumpWidget(_app(provider));
    await tester.pump();

    expect(provider.loads, 1);
    expect(find.text('Loading'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(provider.loads, 2);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Retry GIF'), findsNothing);
  });

  testWidgets('stops after three automatic retries', (tester) async {
    final provider = _TestGifProvider(failures: [503, 503, 503, 503]);
    await tester.pumpWidget(_app(provider));
    await tester.pump();

    for (final delay in [
      const Duration(milliseconds: 800),
      const Duration(milliseconds: 1600),
      const Duration(milliseconds: 3200),
    ]) {
      await tester.pump(delay);
      await tester.pump();
      await tester.pumpAndSettle();
    }

    expect(provider.loads, 4);
    expect(find.text('Retry GIF'), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
    expect(provider.loads, 4);
  });

  testWidgets('automatically retries a GIF request that times out',
      (tester) async {
    final provider = _TestGifProvider(hangs: 1);
    await tester.pumpWidget(_app(provider));
    await tester.pump();

    expect(provider.loads, 1);
    await tester.pump(const Duration(seconds: 20));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(provider.loads, 2);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('permanent failure waits for manual retry', (tester) async {
    final provider = _TestGifProvider(failures: [404]);
    await tester.pumpWidget(_app(provider));
    await tester.pump();
    await tester.pump();

    expect(find.text('Retry GIF'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    expect(provider.loads, 1);

    await tester.tap(find.text('Retry GIF'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(provider.loads, 2);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('successful GIF stays in Flutter image cache when reopened',
      (tester) async {
    final provider = _TestGifProvider();
    await tester.pumpWidget(_app(provider));
    await tester.pumpAndSettle();
    expect(provider.loads, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(_app(provider));
    await tester.pumpAndSettle();

    expect(provider.loads, 1);
  });
}

Widget _app(_TestGifProvider provider) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 120,
        height: 120,
        child: ExerciseGifImage(
          url: 'https://example.test/exercise.gif',
          imageProvider: provider,
          loadingBuilder: (_) => const Text('Loading'),
          errorBuilder: (_, retry) => TextButton(
            onPressed: retry,
            child: const Text('Retry GIF'),
          ),
        ),
      ),
    ),
  );
}

NetworkImageLoadException _statusError(int status) => NetworkImageLoadException(
      statusCode: status,
      uri: Uri.parse('https://example.test/exercise.gif'),
    );

class _TestGifProvider extends ImageProvider<Object> {
  final List<int> failures;
  final int hangs;
  int loads = 0;

  _TestGifProvider({
    this.failures = const [],
    this.hangs = 0,
  });

  @override
  Future<Object> obtainKey(ImageConfiguration configuration) async =>
      'test-gif';

  @override
  ImageStreamCompleter loadImage(
    Object key,
    ImageDecoderCallback decode,
  ) {
    loads++;

    if (loads <= failures.length) {
      return OneFrameImageStreamCompleter(
        Future<ImageInfo>.error(_statusError(failures[loads - 1])),
      );
    }
    if (loads <= failures.length + hangs) {
      return OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
    }

    return MultiFrameImageStreamCompleter(
      codec: _decode(decode),
      scale: 1,
    );
  }

  Future<ui.Codec> _decode(ImageDecoderCallback decode) async {
    final bytes = base64Decode(
      'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
    );
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }
}
