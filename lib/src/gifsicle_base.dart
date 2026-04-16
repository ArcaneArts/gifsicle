import 'dart:io';

abstract final class Gifsicle {
  static Future<bool> isSupported({
    String executable = 'gifsicle',
    List<String> processArguments = const <String>[],
    String? workingDirectory,
    Map<String, String> environment = const <String, String>{},
    bool includeParentEnvironment = true,
    bool runInShell = false,
  }) async {
    try {
      ProcessResult result = await Process.run(
        executable,
        <String>[...processArguments, '--version'],
        workingDirectory: workingDirectory,
        environment: environment,
        includeParentEnvironment: includeParentEnvironment,
        runInShell: runInShell,
      );
      return result.exitCode == 0;
    } on ProcessException catch (_) {
      return false;
    }
  }
}

class GifsicleClient {
  final String executable;
  final List<String> processArguments;
  final String? workingDirectory;
  final Map<String, String> environment;
  final bool includeParentEnvironment;
  final bool runInShell;

  GifsicleClient({
    this.executable = 'gifsicle',
    List<String> processArguments = const <String>[],
    this.workingDirectory,
    Map<String, String> environment = const <String, String>{},
    this.includeParentEnvironment = true,
    this.runInShell = false,
  }) : processArguments = List<String>.unmodifiable(processArguments),
       environment = Map<String, String>.unmodifiable(environment);

  static Future<bool> isSupported({
    String executable = 'gifsicle',
    List<String> processArguments = const <String>[],
    String? workingDirectory,
    Map<String, String> environment = const <String, String>{},
    bool includeParentEnvironment = true,
    bool runInShell = false,
  }) => Gifsicle.isSupported(
    executable: executable,
    processArguments: processArguments,
    workingDirectory: workingDirectory,
    environment: environment,
    includeParentEnvironment: includeParentEnvironment,
    runInShell: runInShell,
  );

  Future<String> version() async {
    List<String> arguments = const <String>['--version'];
    ProcessResult result = await run(arguments: arguments);
    _throwIfNonZero(
      message: 'Unable to read the gifsicle version.',
      arguments: arguments,
      result: result,
    );
    return result.stdout.toString().trim();
  }

  Future<Process> start({required List<String> arguments}) async {
    List<String> fullArguments = _buildArguments(arguments);

    try {
      return await Process.start(
        executable,
        fullArguments,
        workingDirectory: workingDirectory,
        environment: environment,
        includeParentEnvironment: includeParentEnvironment,
        runInShell: runInShell,
      );
    } on ProcessException catch (error) {
      throw GifsicleException(
        message:
            'Unable to start gifsicle. Make sure `$executable` is installed and available on PATH.',
        command: executable,
        arguments: fullArguments,
        cause: error,
      );
    }
  }

  Future<ProcessResult> run({required List<String> arguments}) async {
    List<String> fullArguments = _buildArguments(arguments);

    try {
      return await Process.run(
        executable,
        fullArguments,
        workingDirectory: workingDirectory,
        environment: environment,
        includeParentEnvironment: includeParentEnvironment,
        runInShell: runInShell,
      );
    } on ProcessException catch (error) {
      throw GifsicleException(
        message:
            'Unable to start gifsicle. Make sure `$executable` is installed and available on PATH.',
        command: executable,
        arguments: fullArguments,
        cause: error,
      );
    }
  }

  Future<GifsicleInfo> info({
    required String gifPath,
    List<String> gifsicleArguments = const <String>[],
  }) async {
    List<String> arguments = <String>['--info', ...gifsicleArguments, gifPath];
    List<String> fullArguments = _buildArguments(arguments);
    ProcessResult result = await run(arguments: arguments);
    _throwIfNonZero(
      message: 'Unable to inspect GIF `$gifPath`.',
      arguments: arguments,
      result: result,
    );

    try {
      return GifsicleInfo.parse(
        gifPath: gifPath,
        output: result.stdout.toString(),
      );
    } on FormatException catch (error) {
      throw GifsicleException(
        message: 'Unable to parse gifsicle info output for `$gifPath`.',
        command: executable,
        arguments: fullArguments,
        stdout: result.stdout.toString(),
        stderr: result.stderr.toString(),
        cause: error,
      );
    }
  }

  Future<int> frameCount({
    required String gifPath,
    List<String> gifsicleArguments = const <String>[],
  }) => info(
    gifPath: gifPath,
    gifsicleArguments: gifsicleArguments,
  ).then((details) => details.frameCount);

  Future<GifsicleSize> size({
    required String gifPath,
    List<String> gifsicleArguments = const <String>[],
  }) => info(
    gifPath: gifPath,
    gifsicleArguments: gifsicleArguments,
  ).then((details) => details.size);

  Future<ProcessResult> optimize({
    required String inputPath,
    required String outputPath,
    int? maxDimension,
    int? maxWidth,
    int? maxHeight,
    int? delay,
    int? loopCount,
    int? colors,
    int? lossy,
    String? deleteFrames,
    int? optimizeLevel = 3,
    bool unoptimize = true,
    bool careful = false,
    bool conserveMemory = false,
    List<String> gifsicleArguments = const <String>[],
  }) {
    int? resolvedMaxWidth = maxDimension ?? maxWidth;
    int? resolvedMaxHeight = maxDimension ?? maxHeight;
    String? resolvedDeleteFrames = _normalizeFrameSelection(deleteFrames);

    if (maxDimension != null && (maxWidth != null || maxHeight != null)) {
      throw ArgumentError(
        'Provide either `maxDimension` or `maxWidth`/`maxHeight`, not both.',
      );
    }

    if ((resolvedMaxWidth == null) != (resolvedMaxHeight == null)) {
      throw ArgumentError(
        'Provide both `maxWidth` and `maxHeight` together when resizing.',
      );
    }

    if (resolvedMaxWidth != null && resolvedMaxWidth <= 0) {
      throw ArgumentError.value(
        resolvedMaxWidth,
        'maxWidth',
        'Resize values must be greater than zero.',
      );
    }

    if (resolvedMaxHeight != null && resolvedMaxHeight <= 0) {
      throw ArgumentError.value(
        resolvedMaxHeight,
        'maxHeight',
        'Resize values must be greater than zero.',
      );
    }

    if (delay != null && delay < 0) {
      throw ArgumentError.value(
        delay,
        'delay',
        'Delay must be zero or greater.',
      );
    }

    if (loopCount != null && loopCount < 0) {
      throw ArgumentError.value(
        loopCount,
        'loopCount',
        'Loop count must be zero or greater.',
      );
    }

    if (colors != null && (colors < 2 || colors > 256)) {
      throw ArgumentError.value(
        colors,
        'colors',
        'Colors must be between 2 and 256.',
      );
    }

    if (lossy != null && lossy < 0) {
      throw ArgumentError.value(
        lossy,
        'lossy',
        'Lossy compression must be zero or greater.',
      );
    }

    if (optimizeLevel != null && optimizeLevel < 0) {
      throw ArgumentError.value(
        optimizeLevel,
        'optimizeLevel',
        'Optimize level must be zero or greater.',
      );
    }

    return run(
      arguments: <String>[
        if (unoptimize) '--unoptimize',
        inputPath,
        if (resolvedDeleteFrames != null &&
            resolvedDeleteFrames.isNotEmpty) ...<String>[
          '--delete',
          resolvedDeleteFrames,
        ],
        if (delay != null) ...<String>['--delay', '$delay', '#0-'],
        if (loopCount != null) '--loopcount=$loopCount',
        if (resolvedMaxWidth != null && resolvedMaxHeight != null) ...<String>[
          '--resize-fit',
          '${resolvedMaxWidth}x$resolvedMaxHeight',
        ],
        if (colors != null) ...<String>['--colors', '$colors'],
        if (careful) '--careful',
        if (conserveMemory) '--conserve-memory',
        if (lossy != null) '--lossy=$lossy',
        if (optimizeLevel != null) '--optimize=$optimizeLevel',
        ...gifsicleArguments,
        '--output',
        outputPath,
      ],
    );
  }

  Future<ProcessResult> merge({
    required List<String> inputPaths,
    required String outputPath,
    int? loopCount,
    int? colors,
    int? optimizeLevel = 3,
    bool careful = false,
    bool conserveMemory = false,
    List<String> gifsicleArguments = const <String>[],
  }) {
    if (inputPaths.isEmpty) {
      throw ArgumentError.value(
        inputPaths,
        'inputPaths',
        'Provide at least one GIF to merge.',
      );
    }

    if (loopCount != null && loopCount < 0) {
      throw ArgumentError.value(
        loopCount,
        'loopCount',
        'Loop count must be zero or greater.',
      );
    }

    if (colors != null && (colors < 2 || colors > 256)) {
      throw ArgumentError.value(
        colors,
        'colors',
        'Colors must be between 2 and 256.',
      );
    }

    if (optimizeLevel != null && optimizeLevel < 0) {
      throw ArgumentError.value(
        optimizeLevel,
        'optimizeLevel',
        'Optimize level must be zero or greater.',
      );
    }

    return run(
      arguments: <String>[
        '--merge',
        ...inputPaths,
        if (loopCount != null) '--loopcount=$loopCount',
        if (colors != null) ...<String>['--colors', '$colors'],
        if (careful) '--careful',
        if (conserveMemory) '--conserve-memory',
        if (optimizeLevel != null) '--optimize=$optimizeLevel',
        ...gifsicleArguments,
        '--output',
        outputPath,
      ],
    );
  }

  Future<ProcessResult> explode({
    required String inputPath,
    required String outputPathPrefix,
    bool byName = false,
    List<String> gifsicleArguments = const <String>[],
  }) => run(
    arguments: <String>[
      byName ? '--explode-by-name' : '--explode',
      ...gifsicleArguments,
      '--output',
      outputPathPrefix,
      inputPath,
    ],
  );

  Future<ProcessResult> extractFrame({
    required String inputPath,
    required String outputPath,
    int frame = 0,
    List<String> gifsicleArguments = const <String>[],
  }) {
    if (frame < 0) {
      throw ArgumentError.value(
        frame,
        'frame',
        'Frame index must be zero or greater.',
      );
    }

    return run(
      arguments: <String>[
        inputPath,
        '#$frame',
        ...gifsicleArguments,
        '--output',
        outputPath,
      ],
    );
  }

  List<String> _buildArguments(List<String> arguments) => <String>[
    ...processArguments,
    ...arguments,
  ];

  String? _normalizeFrameSelection(String? deleteFrames) {
    String? trimmedDeleteFrames = deleteFrames?.trim();

    if (trimmedDeleteFrames == null || trimmedDeleteFrames.isEmpty) {
      return null;
    }

    List<String> parts = trimmedDeleteFrames
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .map((part) => part.startsWith('#') ? part : '#$part')
        .toList();

    if (parts.isEmpty) {
      return null;
    }

    return parts.join(',');
  }

  void _throwIfNonZero({
    required String message,
    required List<String> arguments,
    required ProcessResult result,
  }) {
    if (result.exitCode == 0) return;

    throw GifsicleException(
      message: message,
      command: executable,
      arguments: _buildArguments(arguments),
      exitCode: result.exitCode,
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
    );
  }
}

class GifsicleInfo {
  final String gifPath;
  final GifsicleSize size;
  final int frameCount;
  final int? loopCount;
  final List<Duration?> frameDelays;
  final String rawOutput;

  const GifsicleInfo({
    required this.gifPath,
    required this.size,
    required this.frameCount,
    required this.loopCount,
    required this.frameDelays,
    required this.rawOutput,
  });

  factory GifsicleInfo.parse({
    required String gifPath,
    required String output,
  }) {
    RegExpMatch? sizeMatch = RegExp(
      r'logical screen (\d+)x(\d+)',
    ).firstMatch(output);

    if (sizeMatch == null) {
      throw FormatException('Missing logical screen information.');
    }

    int width = int.tryParse(sizeMatch.group(1) ?? '') ?? 0;
    int height = int.tryParse(sizeMatch.group(2) ?? '') ?? 0;
    int? loopCount = int.tryParse(
      RegExp(r'loop count (\d+)').firstMatch(output)?.group(1) ?? '',
    );
    List<Duration?> frameDelays = _parseFrameDelays(output);
    int frameCount = RegExp(
      r'^\s+\+ image #\d+',
      multiLine: true,
    ).allMatches(output).length;

    if (frameCount == 0) {
      RegExpMatch? imageCountMatch = RegExp(
        r'(\d+) images?',
      ).firstMatch(output);
      frameCount = int.tryParse(imageCountMatch?.group(1) ?? '') ?? 0;
    }

    if (width <= 0 || height <= 0 || frameCount <= 0) {
      throw FormatException('Incomplete gifsicle info output.');
    }

    return GifsicleInfo(
      gifPath: gifPath,
      size: GifsicleSize(width: width, height: height),
      frameCount: frameCount,
      loopCount: loopCount,
      frameDelays: List<Duration?>.unmodifiable(frameDelays),
      rawOutput: output.trim(),
    );
  }

  static List<Duration?> _parseFrameDelays(String output) {
    List<Duration?> frameDelays = <Duration?>[];
    List<String> lines = output.split('\n');

    for (String line in lines) {
      if (RegExp(r'^\s+\+ image #\d+').hasMatch(line)) {
        frameDelays.add(null);
        continue;
      }

      RegExpMatch? delayMatch = RegExp(r'delay ([0-9.]+)s').firstMatch(line);
      if (delayMatch == null || frameDelays.isEmpty) {
        continue;
      }

      double? seconds = double.tryParse(delayMatch.group(1) ?? '');
      if (seconds == null) {
        continue;
      }

      frameDelays[frameDelays.length - 1] = Duration(
        milliseconds: (seconds * 1000).round(),
      );
    }

    return frameDelays;
  }

  bool get isAnimated => frameCount > 1;

  @override
  String toString() =>
      'GifsicleInfo(gifPath: $gifPath, size: $size, frameCount: $frameCount, loopCount: $loopCount)';
}

class GifsicleSize {
  final int width;
  final int height;

  const GifsicleSize({required this.width, required this.height});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GifsicleSize &&
          runtimeType == other.runtimeType &&
          width == other.width &&
          height == other.height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => '${width}x$height';
}

class GifsicleException implements Exception {
  final String message;
  final String command;
  final List<String> arguments;
  final int? exitCode;
  final String? stdout;
  final String? stderr;
  final Object? cause;

  GifsicleException({
    required this.message,
    required this.command,
    required List<String> arguments,
    this.exitCode,
    this.stdout,
    this.stderr,
    this.cause,
  }) : arguments = List<String>.unmodifiable(arguments);

  @override
  String toString() {
    StringBuffer buffer = StringBuffer('GifsicleException: $message');

    buffer.write(' Command: $command');

    if (arguments.isNotEmpty) {
      buffer.write(' ${arguments.join(' ')}');
    }

    if (exitCode != null) {
      buffer.write(' Exit code: $exitCode.');
    }

    if (stdout != null && stdout!.trim().isNotEmpty) {
      buffer.write(' STDOUT: ${stdout!.trim()}');
    }

    if (stderr != null && stderr!.trim().isNotEmpty) {
      buffer.write(' STDERR: ${stderr!.trim()}');
    }

    if (cause != null) {
      buffer.write(' Cause: $cause');
    }

    return buffer.toString();
  }
}
