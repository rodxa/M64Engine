import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';

import 'compile_result.dart';
import 'simulator_snapshot.dart';

const _executableAsset = 'assets/winmips64/WinMIPS64.exe';
const _configurationAsset = 'assets/winmips64/winmips64.ini';
const _winMipsChannel = MethodChannel('m64_engine/winmips64');

Directory? _workingDirectory;
final StreamController<SimulatorSnapshot> _simulatorUpdates =
    StreamController<SimulatorSnapshot>.broadcast(sync: true);

Stream<SimulatorSnapshot> winMips64SimulatorUpdates() =>
    _simulatorUpdates.stream;

Future<CompilationResult> startWinMips64(String source) async {
  if (!Platform.isWindows) {
    return const CompilationResult(
      success: false,
      output: 'WinMIPS64 is only available in the Windows desktop app.',
    );
  }
  if (source.trim().isEmpty) {
    return const CompilationResult(
      success: false,
      output: 'Enter some MIPS64 assembly code before running.',
    );
  }

  late final Directory workingDirectory;
  try {
    workingDirectory = await Directory.systemTemp.createTemp(
      'm64engine-winmips64-',
    );
  } on FileSystemException catch (error) {
    return CompilationResult(
      success: false,
      output:
          'Could not create a temporary WinMIPS64 directory: ${error.message}',
    );
  }

  try {
    final executableData = await rootBundle.load(_executableAsset);
    final configurationData = await rootBundle.load(_configurationAsset);
    final executable = File('${workingDirectory.path}\\WinMIPS64.exe');
    await executable.writeAsBytes(
      executableData.buffer.asUint8List(
        executableData.offsetInBytes,
        executableData.lengthInBytes,
      ),
      flush: true,
    );
    await File('${workingDirectory.path}\\winmips64.ini').writeAsBytes(
      configurationData.buffer.asUint8List(
        configurationData.offsetInBytes,
        configurationData.lengthInBytes,
      ),
      flush: true,
    );
    final sourceFile = File('${workingDirectory.path}\\program.s');
    await sourceFile.writeAsString(source, flush: true);
    _winMipsChannel.setMethodCallHandler((call) async {
      if (call.method != 'simulatorUpdate') {
        throw MissingPluginException(
          'Unknown WinMIPS64 callback: ${call.method}',
        );
      }
      final payload = call.arguments;
      if (payload is! String) {
        throw PlatformException(
          code: 'invalid_simulator_update',
          message: 'WinMIPS64 sent an invalid simulator snapshot.',
        );
      }
      try {
        _simulatorUpdates.add(SimulatorSnapshot.decode(payload));
      } on FormatException catch (error) {
        throw PlatformException(
          code: 'invalid_simulator_update',
          message: 'Could not decode WinMIPS64 state: ${error.message}',
        );
      }
    });

    await _winMipsChannel.invokeMethod<void>('start', {
      'executablePath': executable.path,
      'sourcePath': sourceFile.path,
    });
    _workingDirectory = workingDirectory;
    return const CompilationResult(
      success: true,
      output: 'WinMIPS64 is running.',
    );
  } on PlatformException catch (error) {
    await _deleteWorkingDirectory(workingDirectory);
    return CompilationResult(
      success: false,
      output: 'Could not start WinMIPS64: ${error.message ?? error.code}',
    );
  } on MissingPluginException {
    await _deleteWorkingDirectory(workingDirectory);
    return const CompilationResult(
      success: false,
      output:
          'The WinMIPS64 window host is unavailable. Rebuild the Windows desktop app.',
    );
  } on FileSystemException catch (error) {
    await _deleteWorkingDirectory(workingDirectory);
    return CompilationResult(
      success: false,
      output: 'Could not prepare WinMIPS64: ${error.message}',
    );
  } on FlutterError catch (error) {
    await _deleteWorkingDirectory(workingDirectory);
    return CompilationResult(
      success: false,
      output:
          'Could not load the bundled WinMIPS64 simulator: ${error.message}',
    );
  }
}

Future<CompilationResult> sendWinMips64Input(String text) async {
  if (!Platform.isWindows) {
    return const CompilationResult(
      success: false,
      output: 'WinMIPS64 is only available in the Windows desktop app.',
    );
  }
  if (_workingDirectory == null) {
    return const CompilationResult(
      success: false,
      output: 'WinMIPS64 is not running.',
    );
  }
  try {
    await _winMipsChannel.invokeMethod<void>('sendInput', {'text': text});
    return const CompilationResult(success: true, output: '');
  } on PlatformException catch (error) {
    return CompilationResult(
      success: false,
      output: 'Could not send terminal input: ${error.message ?? error.code}',
    );
  } on MissingPluginException {
    return const CompilationResult(
      success: false,
      output:
          'The WinMIPS64 window host is unavailable. Rebuild the Windows desktop app.',
    );
  }
}

Future<CompilationResult> sendWinMips64CharacterState(
  String character,
  bool isDown,
) async {
  if (!Platform.isWindows) {
    return const CompilationResult(
      success: false,
      output: 'WinMIPS64 is only available in the Windows desktop app.',
    );
  }
  if (_workingDirectory == null) {
    return const CompilationResult(
      success: false,
      output: 'WinMIPS64 is not running.',
    );
  }
  try {
    await _winMipsChannel.invokeMethod<void>('sendCharacterState', {
      'character': character,
      'isDown': isDown,
    });
    return const CompilationResult(success: true, output: '');
  } on PlatformException catch (error) {
    return CompilationResult(
      success: false,
      output:
          'Could not update simulator character state: ${error.message ?? error.code}',
    );
  } on MissingPluginException {
    return const CompilationResult(
      success: false,
      output:
          'The WinMIPS64 window host is unavailable. Rebuild the Windows desktop app.',
    );
  }
}

Future<CompilationResult> stopWinMips64() async {
  final workingDirectory = _workingDirectory;
  try {
    await _winMipsChannel.invokeMethod<void>('stop');
  } on PlatformException catch (error) {
    return CompilationResult(
      success: false,
      output: 'Could not stop WinMIPS64: ${error.message ?? error.code}',
    );
  } on MissingPluginException {
    return const CompilationResult(
      success: false,
      output:
          'The WinMIPS64 window host is unavailable. Rebuild the Windows desktop app.',
    );
  }

  _workingDirectory = null;
  if (workingDirectory != null) {
    try {
      await _deleteWorkingDirectory(workingDirectory);
    } on FileSystemException catch (error) {
      return CompilationResult(
        success: false,
        output:
            'WinMIPS64 stopped, but its temporary files remain: ${error.message}',
      );
    }
  }
  return const CompilationResult(success: true, output: 'WinMIPS64 stopped.');
}

Future<void> _deleteWorkingDirectory(Directory directory) async {
  if (await directory.exists()) {
    await directory.delete(recursive: true);
  }
}
