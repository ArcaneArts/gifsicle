import 'dart:convert';
import 'dart:io';

import 'package:gifsicle/gifsicle.dart';
import 'package:test/test.dart';

const String _singlePixelGifBase64 =
    'R0lGODlhAQABAIABAP///wAAACwAAAAAAQABAAACAkQBADs=';

Future<void> main() async {
  bool supported = await Gifsicle.isSupported();

  test('reports support status without throwing', () async {
    bool staticSupport = await Gifsicle.isSupported();
    bool clientSupport = await GifsicleClient.isSupported();

    expect(staticSupport, clientSupport);
  });

  test('throws a typed exception when the executable is missing', () async {
    GifsicleClient client = GifsicleClient(executable: 'missing-gifsicle-bin');

    await expectLater(
      client.version(),
      throwsA(
        isA<GifsicleException>().having(
          (GifsicleException error) => error.command,
          'command',
          'missing-gifsicle-bin',
        ),
      ),
    );
  });

  group('integration', () {
    late Directory tempDirectory;
    late GifsicleClient client;
    late _GifFixturePaths fixtures;

    setUpAll(() async {
      tempDirectory = await Directory.systemTemp.createTemp('gifsicle_test_');
      client = GifsicleClient();
      fixtures = await _createGifFixtures(tempDirectory);
    });

    tearDownAll(() async {
      if (await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    test('reads the installed gifsicle version', () async {
      String version = await client.version();
      expect(version, contains('Gifsicle'));
    });

    test('reads info, frame count, and size', () async {
      GifsicleInfo info = await client.info(gifPath: fixtures.animatedGifPath);
      int frameCount = await client.frameCount(
        gifPath: fixtures.animatedGifPath,
      );
      GifsicleSize size = await client.size(gifPath: fixtures.animatedGifPath);

      expect(info.frameCount, 2);
      expect(info.isAnimated, isTrue);
      expect(info.loopCount, isNull);
      expect(info.frameDelays, const <Duration?>[null, null]);
      expect(frameCount, 2);
      expect(size, const GifsicleSize(width: 4, height: 4));
      expect(info.rawOutput, contains('logical screen 4x4'));
    });

    test('optimizes, resizes, and deletes frames into a new GIF', () async {
      String outputPath = '${tempDirectory.path}/optimized.gif';
      ProcessResult result = await client.optimize(
        inputPath: fixtures.animatedGifPath,
        outputPath: outputPath,
        maxDimension: 2,
        deleteFrames: '1',
      );

      expect(result.exitCode, 0, reason: result.stderr.toString());
      expect(await File(outputPath).exists(), isTrue);
      expect(await client.frameCount(gifPath: outputPath), 1);
      expect(
        await client.size(gifPath: outputPath),
        const GifsicleSize(width: 2, height: 2),
      );
    });

    test('optimizes with timing options and additional safety flags', () async {
      String outputPath = '${tempDirectory.path}/animated-options.gif';
      ProcessResult result = await client.optimize(
        inputPath: fixtures.scaledGifPath,
        outputPath: outputPath,
        delay: 7,
        loopCount: 2,
        colors: 2,
        careful: true,
        conserveMemory: true,
      );

      expect(result.exitCode, 0, reason: result.stderr.toString());

      GifsicleInfo info = await client.info(gifPath: outputPath);
      expect(info.loopCount, 2);
      expect(info.isAnimated, isFalse);
      expect(info.frameDelays, const <Duration?>[Duration(milliseconds: 70)]);
    });

    test('merges multiple GIFs into a looping animation', () async {
      String outputPath = '${tempDirectory.path}/merged.gif';
      ProcessResult result = await client.merge(
        inputPaths: <String>[
          fixtures.scaledGifPath,
          fixtures.scaledSmallGifPath,
        ],
        outputPath: outputPath,
        loopCount: 3,
        colors: 2,
        careful: true,
        conserveMemory: true,
      );

      expect(result.exitCode, 0, reason: result.stderr.toString());

      GifsicleInfo info = await client.info(gifPath: outputPath);
      expect(info.frameCount, 2);
      expect(info.loopCount, 3);
      expect(info.isAnimated, isTrue);
    });

    test('explodes each frame to a numbered output file', () async {
      String outputPrefix = '${tempDirectory.path}/frame';
      ProcessResult result = await client.explode(
        inputPath: fixtures.animatedGifPath,
        outputPathPrefix: outputPrefix,
      );

      expect(result.exitCode, 0, reason: result.stderr.toString());
      expect(await File('$outputPrefix.000').exists(), isTrue);
      expect(await File('$outputPrefix.001').exists(), isTrue);
    });

    test('extracts a single frame to its own GIF', () async {
      String outputPath = '${tempDirectory.path}/frame-0.gif';
      ProcessResult result = await client.extractFrame(
        inputPath: fixtures.animatedGifPath,
        outputPath: outputPath,
        frame: 0,
      );

      expect(result.exitCode, 0, reason: result.stderr.toString());
      expect(await File(outputPath).exists(), isTrue);
      expect(await client.frameCount(gifPath: outputPath), 1);
      expect(
        await client.size(gifPath: outputPath),
        const GifsicleSize(width: 4, height: 4),
      );
    });

    test('validates resize arguments before running gifsicle', () async {
      expect(
        () => client.optimize(
          inputPath: fixtures.animatedGifPath,
          outputPath: '${tempDirectory.path}/bad.gif',
          maxWidth: 10,
        ),
        throwsArgumentError,
      );
    });

    test('validates merge inputs before running gifsicle', () async {
      expect(
        () => client.merge(
          inputPaths: const <String>[],
          outputPath: '${tempDirectory.path}/bad-merge.gif',
        ),
        throwsArgumentError,
      );
    });
  }, skip: supported ? false : 'gifsicle is not installed');
}

Future<_GifFixturePaths> _createGifFixtures(Directory directory) async {
  File sourceGif = File('${directory.path}/source.gif');
  File scaledGif = File('${directory.path}/scaled.gif');
  File scaledSmallGif = File('${directory.path}/scaled-small.gif');
  File animatedGif = File('${directory.path}/animated.gif');

  await sourceGif.writeAsBytes(
    base64Decode(_singlePixelGifBase64),
    flush: true,
  );

  ProcessResult scaleResult = await Process.run('gifsicle', <String>[
    sourceGif.path,
    '--scale',
    '4',
    '--output',
    scaledGif.path,
  ]);

  if (scaleResult.exitCode != 0) {
    throw StateError(scaleResult.stderr.toString());
  }

  ProcessResult scaleSmallResult = await Process.run('gifsicle', <String>[
    sourceGif.path,
    '--scale',
    '2',
    '--output',
    scaledSmallGif.path,
  ]);

  if (scaleSmallResult.exitCode != 0) {
    throw StateError(scaleSmallResult.stderr.toString());
  }

  ProcessResult mergeResult = await Process.run('gifsicle', <String>[
    '--merge',
    scaledGif.path,
    scaledSmallGif.path,
    '--output',
    animatedGif.path,
  ]);

  if (mergeResult.exitCode != 0) {
    throw StateError(mergeResult.stderr.toString());
  }

  return _GifFixturePaths(
    scaledGifPath: scaledGif.path,
    scaledSmallGifPath: scaledSmallGif.path,
    animatedGifPath: animatedGif.path,
  );
}

class _GifFixturePaths {
  final String scaledGifPath;
  final String scaledSmallGifPath;
  final String animatedGifPath;

  const _GifFixturePaths({
    required this.scaledGifPath,
    required this.scaledSmallGifPath,
    required this.animatedGifPath,
  });
}
