import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m64_engine/main.dart';
import 'package:m64_engine/M64_language.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/re_highlight.dart';

void main() {
  test('highlights dadd as a whole word without case sensitivity', () {
    final highlighter = Highlight()
      ..registerLanguage('m64', createM64LanguageMode());
    final result = highlighter.highlight(
      code: 'dadd daddExtra mydadd DADD dadd2',
      language: 'm64',
    );
    final highlighted = result.toHtml();
    expect(
      RegExp('<span class="hljs-arithmetic">').allMatches(highlighted).length,
      2,
    );
    expect(highlighted, contains('<span class="hljs-arithmetic">dadd</span>'));
    expect(highlighted, contains('<span class="hljs-arithmetic">DADD</span>'));
  });

  test('highlights r1 as a register', () {
    final highlighter = Highlight()
      ..registerLanguage('m64', createM64LanguageMode());
    final result = highlighter.highlight(
      code: 'r1 r10 xr1 R1',
      language: 'm64',
    );
    final highlighted = result.toHtml();

    expect(
      RegExp('<span class="hljs-register">').allMatches(highlighted).length,
      3,
    );
    expect(highlighted, contains('<span class="hljs-register">r1</span>'));
    expect(highlighted, contains('<span class="hljs-register">r10</span>'));
    expect(highlighted, contains('<span class="hljs-register">R1</span>'));
    expect(
      highlighted,
      isNot(contains('<span class="hljs-register">xr1</span>')),
    );
  });

  test('highlights assembler directives with their leading dot', () {
    final highlighter = Highlight()
      ..registerLanguage('m64', createM64LanguageMode());
    final result = highlighter.highlight(
      code: '.data .text .data2 data',
      language: 'm64',
    );
    final highlighted = result.toHtml();

    expect(
      RegExp('<span class="hljs-directives">').allMatches(highlighted).length,
      2,
    );
    expect(highlighted, contains('<span class="hljs-directives">.data</span>'));
    expect(highlighted, contains('<span class="hljs-directives">.text</span>'));
    expect(highlighted, isNot(contains('hljs-directives">.data2')));
  });

  test('highlights text inside double quotes as a string', () {
    final highlighter = Highlight()
      ..registerLanguage('m64', createM64LanguageMode());
    final result = highlighter.highlight(
      code: r'.asciiz "hello dadd \"world\""',
      language: 'm64',
    );
    final highlighted = result.toHtml();

    expect(
      highlighted,
      contains(
        r'<span class="hljs-string">&quot;hello dadd \&quot;world\&quot;&quot;</span>',
      ),
    );
    expect(highlighted, isNot(contains('<span class="hljs-string">.asciiz')));
  });

  test('highlights labels followed by a colon', () {
    final highlighter = Highlight()
      ..registerLanguage('m64', createM64LanguageMode());
    final result = highlighter.highlight(
      code: 'Tag: dadd plain "Text: string" Next_Tag:',
      language: 'm64',
    );
    final highlighted = result.toHtml();

    expect(
      RegExp('<span class="hljs-label">').allMatches(highlighted).length,
      2,
    );
    expect(highlighted, contains('<span class="hljs-label">Tag:</span>'));
    expect(highlighted, contains('<span class="hljs-label">Next_Tag:</span>'));
    expect(highlighted, isNot(contains('<span class="hljs-label">plain')));
    expect(highlighted, isNot(contains('<span class="hljs-label">Text:')));
  });

  test('highlights opening and closing parentheses', () {
    final highlighter = Highlight()
      ..registerLanguage('m64', createM64LanguageMode());
    final result = highlighter.highlight(code: 'ld r1,0(r2)', language: 'm64');
    final highlighted = result.toHtml();

    expect(
      RegExp('<span class="hljs-parentesis">').allMatches(highlighted).length,
      2,
    );
    expect(highlighted, contains('<span class="hljs-parentesis">(</span>'));
    expect(highlighted, contains('<span class="hljs-parentesis">)</span>'));
  });

  testWidgets('shows the terminal by default with an empty editor', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const M64EngineApp());

    expect(find.text('M64Engine'), findsOneWidget);
    expect(find.text('Code'), findsOneWidget);
    expect(find.byKey(const ValueKey('canvasTab')), findsOneWidget);
    expect(find.byKey(const ValueKey('terminalTab')), findsOneWidget);
    expect(find.text('Terminal'), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('terminalTab'))).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('canvasTab'))).dx),
    );
    expect(
      find.textContaining('Run your program to start WinMIPS64.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('terminalKeyboardListener')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('runProgramButton')), findsOneWidget);
    expect(find.byKey(const ValueKey('projectMenuButton')), findsOneWidget);
    expect(find.text('Compile'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('projectMenuButton')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('revealProjectsFolderMenuItem')),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    final editor = tester.widget<CodeEditor>(find.byType(CodeEditor));
    expect(editor.controller?.text, isEmpty);
    expect(editor.style?.codeTheme?.languages, contains('m64'));
    expect(find.text('Run'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('switches the right panel between canvas and terminal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const M64EngineApp());

    expect(
      find.byKey(const ValueKey('terminalKeyboardListener')),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('canvasTab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('canvasTab')));
    await tester.pumpAndSettle();
    expect(find.text('Canvas'), findsNWidgets(2));
    expect(
      find.byKey(const ValueKey('terminalKeyboardListener')),
      findsNothing,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('terminalTab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('terminalTab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('runProgramButton')), findsOneWidget);
    expect(find.byKey(const ValueKey('runButton')), findsNothing);
    expect(
      find.textContaining('Run your program to start WinMIPS64.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('terminalKeyboardListener')),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Run a program to enter input'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('canvasTab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('canvasTab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('runButton')), findsNothing);
    expect(find.byKey(const ValueKey('canvasTab')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('runProgramButton')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('terminalKeyboardListener')),
      findsOneWidget,
    );
    expect(find.text('WinMIPS64 I/O'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows both panels on a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const M64EngineApp());

    expect(find.text('Code'), findsOneWidget);
    expect(find.byKey(const ValueKey('canvasTab')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opens simulator statistics, cycles, registers, and data tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const M64EngineApp());

    for (final tab in [
      ('statisticsTab', 'Statistics', 2),
      ('cyclesTab', 'Pipeline Cycles', 1),
      ('registersTab', 'Registers', 2),
      ('dataTab', 'Data Memory', 1),
    ]) {
      final tabFinder = find.byKey(ValueKey(tab.$1));
      await tester.ensureVisible(tabFinder);
      await tester.pumpAndSettle();
      await tester.tap(tabFinder);
      await tester.pumpAndSettle();
      expect(find.text(tab.$2), findsNWidgets(tab.$3));
      expect(
        find.text('Run a program to view simulator state.'),
        findsOneWidget,
      );
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
