import 'compile_result.dart';

Future<CompilationResult> startWinMips64(String source) async {
  return const CompilationResult(
    success: false,
    output: 'WinMIPS64 is only available in the Windows desktop app.',
  );
}

Future<CompilationResult> readWinMips64Terminal() async {
  return const CompilationResult(
    success: false,
    output: 'WinMIPS64 is only available in the Windows desktop app.',
  );
}

Future<CompilationResult> sendWinMips64Input(String text) async {
  return const CompilationResult(
    success: false,
    output: 'WinMIPS64 is only available in the Windows desktop app.',
  );
}

Future<CompilationResult> stopWinMips64() async {
  return const CompilationResult(success: true, output: 'WinMIPS64 stopped.');
}
