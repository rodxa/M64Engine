import 'package:flutter/material.dart';
import 'package:re_editor/re_editor.dart';

import 'M64_language.dart';

const _background = Color(0xFF151515);
const _panel = Color(0xFF1E1E1E);
const _border = Color(0xFF343434);
const _text = Color(0xFFE0E0E0);
const _muted = Color(0xFF888888);

void main() {
  runApp(const M64EngineApp());
}

class M64EngineApp extends StatelessWidget {
  const M64EngineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'M64Engine',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: _background,
        colorScheme: ThemeData.dark().colorScheme.copyWith(
          primary: const Color.fromARGB(255, 78, 105, 101),
        ),
      ),
      home: const EditorScreen(),
    );
  }
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final CodeLineEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = CodeLineEditingController.fromText('');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('M64Engine'),
        backgroundColor: const Color.fromARGB(255, 55, 63, 60),
        foregroundColor: _text,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _border),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final editor = _EditorPane(controller: _controller);
          const canvas = _CanvasPane();

          return Padding(
            padding: const EdgeInsets.all(12),
            child: constraints.maxWidth < 700
                ? Column(
                    children: [
                      Expanded(child: editor),
                      const SizedBox(height: 12),
                      Expanded(child: canvas),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: editor),
                      const SizedBox(width: 12),
                      Expanded(child: canvas),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _EditorPane extends StatelessWidget {
  const _EditorPane({required this.controller});

  final CodeLineEditingController controller;

  @override
  Widget build(BuildContext context) {
    return _Pane(
      title: 'Code',
      child: CodeEditor(
        controller: controller,
        autofocus: false,
        hint: 'Start writing code...',
        wordWrap: false,
        padding: const EdgeInsets.all(12),
        style: CodeEditorStyle(
          fontFamily: 'Consolas',
          fontFamilyFallback: ['monospace'],
          fontSize: 14,
          textColor: _text,
          hintTextColor: _muted,
          backgroundColor: _panel,
          cursorColor: _text,
          cursorLineColor: Color(0xFF292929),
          selectionColor: Color.fromARGB(19, 255, 255, 255),
          codeTheme: createM64HighlightTheme(),
        ),
        indicatorBuilder:
            (context, editingController, chunkController, notifier) {
              return DefaultCodeLineNumber(
                controller: editingController,
                notifier: notifier,
                textStyle: const TextStyle(
                  color: _muted,
                  fontFamily: 'Consolas',
                  fontSize: 13,
                ),
              );
            },
      ),
    );
  }
}

class _CanvasPane extends StatelessWidget {
  const _CanvasPane();

  @override
  Widget build(BuildContext context) {
    return const _Pane(
      title: 'Canvas',
      child: ColoredBox(color: Color(0xFF181818)),
    );
  }
}

class _Pane extends StatelessWidget {
  const _Pane({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child: Text(
            title,
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
        ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _panel,
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(4),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}
