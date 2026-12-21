import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';

import 'compile_result.dart';

const _jarAsset = 'assets/edumips64/edumips64-1.4.0.jar';
const _simulatorTimeout = Duration(seconds: 20);

Future<CompilationResult> compileMips64(String source) async {
  return _runMips64(source, runProgram: false);
}

Future<CompilationResult> runMips64(String source) async {
  return _runMips64(source, runProgram: true);
}

Future<CompilationResult> _runMips64(
  String source, {
  required bool runProgram,
}) async {
  if (!Platform.isWindows) {
    return CompilationResult(
      success: false,
      output: runProgram
          ? 'EduMIPS64 execution is only available in the Windows desktop app.'
          : 'EduMIPS64 compilation is only available in the Windows desktop app.',
    );
  }
  if (source.trim().isEmpty) {
    return CompilationResult(
      success: false,
      output: runProgram
          ? 'Enter some MIPS64 assembly code before running.'
          : 'Enter some MIPS64 assembly code before compiling.',
    );
  }

  final javaExecutable = await _findJavaExecutable();
  if (javaExecutable == null) {
    return const CompilationResult(
      success: false,
      output:
          'Java was not found. Install Java 21 or set JAVA_HOME, then restart M64Engine.',
    );
  }

  Directory? workingDirectory;
  late CompilationResult result;
  String? cleanupError;

  try {
    workingDirectory = await Directory.systemTemp.createTemp('m64engine-');
    final jarData = await rootBundle.load(_jarAsset);
    final jarFile = File('${workingDirectory.path}\\edumips64.jar');
    await jarFile.writeAsBytes(
      jarData.buffer.asUint8List(jarData.offsetInBytes, jarData.lengthInBytes),
      flush: true,
    );
    await File(
      '${workingDirectory.path}\\program.s',
    ).writeAsString(source, encoding: utf8, flush: true);

    if (runProgram) {
      final validation = await _validateSourceForExecution(
        javaExecutable,
        jarFile,
        workingDirectory,
      );
      result = validation.success
          ? await _runSimulator(
              javaExecutable,
              jarFile,
              workingDirectory,
              runProgram: true,
            )
          : validation;
    } else {
      result = await _runSimulator(
        javaExecutable,
        jarFile,
        workingDirectory,
        runProgram: false,
      );
    }
  } on ProcessException catch (error) {
    result = CompilationResult(
      success: false,
      output: 'Could not start EduMIPS64: ${error.message}',
    );
  } on FileSystemException catch (error) {
    result = CompilationResult(
      success: false,
      output:
          'Could not prepare the source file for EduMIPS64: ${error.message}',
    );
  } on FlutterError catch (error) {
    result = CompilationResult(
      success: false,
      output: 'Could not load the bundled EduMIPS64 files: ${error.message}',
    );
  } finally {
    if (workingDirectory != null && await workingDirectory.exists()) {
      try {
        await workingDirectory.delete(recursive: true);
      } on FileSystemException catch (error) {
        cleanupError = error.message;
      }
    }
  }

  if (cleanupError != null) {
    return CompilationResult(
      success: false,
      output:
          '${result.output}\n\nCould not remove temporary compile files: $cleanupError',
    );
  }
  return result;
}

Future<CompilationResult> _validateSourceForExecution(
  String javaExecutable,
  File jarFile,
  Directory workingDirectory,
) async {
  final process = await Process.start(javaExecutable, [
    '-jar',
    jarFile.path,
    '--headless',
    '--no-banner',
    '--verbose',
  ], workingDirectory: workingDirectory.path);
  final stdoutFuture = utf8.decoder.bind(process.stdout).join();
  final stderrFuture = utf8.decoder.bind(process.stderr).join();

  process.stdin.write('load program.s\nexit\n');
  await process.stdin.flush();
  await process.stdin.close();

  late int exitCode;
  try {
    exitCode = await process.exitCode.timeout(_simulatorTimeout);
  } on TimeoutException {
    process.kill();
    await process.exitCode;
    final output = await _collectOutput(stdoutFuture, stderrFuture);
    return CompilationResult(
      success: false,
      output: 'EduMIPS64 took too long to check the source.\n\n$output',
    );
  }

  final stdout = await stdoutFuture;
  final stderr = await stderrFuture;
  final loaded = stdout.contains('[RUNNING]');
  final hasWarnings = stdout.contains('File loaded with warnings:');

  if (exitCode != 0 || !loaded || hasWarnings) {
    final details = _joinOutput(stdout, stderr);
    return CompilationResult(
      success: false,
      output: hasWarnings
          ? 'Fix the EduMIPS64 warnings before running.\n\n$details'
          : details,
    );
  }

  return const CompilationResult(
    success: true,
    output: 'EduMIPS64 loaded the source without warnings.',
  );
}

Future<CompilationResult> _runSimulator(
  String javaExecutable,
  File jarFile,
  Directory workingDirectory, {
  required bool runProgram,
}) async {
  final arguments = [
    '-jar',
    jarFile.path,
    '--headless',
    '--no-banner',
    if (runProgram) '--verbose',
  ];
  final process = await Process.start(
    javaExecutable,
    arguments,
    workingDirectory: workingDirectory.path,
  );
  final stdoutFuture = utf8.decoder.bind(process.stdout).join();
  final stderrFuture = utf8.decoder.bind(process.stderr).join();

  process.stdin.write(
    runProgram ? 'load program.s\nrun\nexit\n' : 'load program.s\nexit\n',
  );
  await process.stdin.flush();
  await process.stdin.close();

  late int exitCode;
  try {
    exitCode = await process.exitCode.timeout(_simulatorTimeout);
  } on TimeoutException {
    process.kill();
    await process.exitCode;
    final output = await _collectOutput(stdoutFuture, stderrFuture);
    return CompilationResult(
      success: false,
      output:
          'EduMIPS64 did not finish within 20 seconds. The program may be waiting for input or may not terminate.\n\n$output',
    );
  }

  final stdout = await stdoutFuture;
  final stderr = await stderrFuture;
  final succeeded = runProgram
      ? stdout.contains('[HALTED]') || stdout.contains('Execution ended.')
      : stdout.contains('[RUNNING]');

  if (exitCode != 0 || !succeeded) {
    return CompilationResult(
      success: false,
      output: _joinOutput(stdout, stderr),
    );
  }

  if (runProgram) {
    return CompilationResult(
      success: true,
      output: _joinOutput(stdout, stderr),
    );
  }

  final warnings = stderr.trim();
  return CompilationResult(
    success: true,
    output: warnings.isEmpty
        ? 'EduMIPS64 assembled the source successfully.'
        : 'EduMIPS64 assembled the source successfully.\n\n$warnings',
  );
}

Future<String> _collectOutput(
  Future<String> stdoutFuture,
  Future<String> stderrFuture,
) async {
  final output = await Future.wait([stdoutFuture, stderrFuture]);
  return _joinOutput(output[0], output[1]);
}

String _joinOutput(String stdout, String stderr) {
  final parts = [
    stdout.trim(),
    stderr.trim(),
  ].where((part) => part.isNotEmpty).toList();
  return parts.isEmpty
      ? 'EduMIPS64 could not assemble the source.'
      : parts.join('\n\n');
}

Future<String?> _findJavaExecutable() async {
  final environment = Platform.environment;
  final candidates = <String>[];

  final javaHome = environment['JAVA_HOME'];
  if (javaHome != null && javaHome.isNotEmpty) {
    candidates.add('$javaHome\\bin\\java.exe');
  }

  final programFiles = environment['ProgramFiles'];
  if (programFiles != null) {
    candidates.add(
      '$programFiles\\Android\\Android Studio\\jbr\\bin\\java.exe',
    );
    candidates.add('$programFiles\\Java\\bin\\java.exe');
  }

  final localAppData = environment['LOCALAPPDATA'];
  if (localAppData != null) {
    candidates.add(
      '$localAppData\\Programs\\Android Studio\\jbr\\bin\\java.exe',
    );
  }

  for (final directory in (environment['PATH'] ?? '').split(';')) {
    final path = directory.trim().replaceAll('"', '');
    if (path.isNotEmpty) {
      candidates.add('$path\\java.exe');
    }
  }

  for (final candidate in candidates) {
    if (await File(candidate).exists()) {
      return candidate;
    }
  }
  return null;
}
