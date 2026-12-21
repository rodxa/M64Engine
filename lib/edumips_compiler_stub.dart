import 'compile_result.dart';

Future<CompilationResult> compileMips64(String source) async {
  return const CompilationResult(
    success: false,
    output:
        'EduMIPS64 compilation is only available in the Windows desktop app.',
  );
}

Future<CompilationResult> runMips64(String source) async {
  return const CompilationResult(
    success: false,
    output: 'EduMIPS64 execution is only available in the Windows desktop app.',
  );
}
