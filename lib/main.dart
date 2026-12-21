import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:re_editor/re_editor.dart';

import 'compile_result.dart';
import 'winmips64_host_stub.dart'
    if (dart.library.io) 'winmips64_host_io.dart'
    as simulator;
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
  final ScrollController _terminalScrollController = ScrollController();
  final FocusNode _terminalFocusNode = FocusNode();
  Future<void> _terminalInputQueue = Future<void>.value();
  StreamSubscription<String>? _terminalOutputSubscription;
  bool _isRunning = false;
  bool _isStarting = false;
  bool _isStopping = false;
  bool _hasTerminalUpdate = false;
  bool _showTerminal = false;
  String _terminalOutput = 'Run your program to start WinMIPS64.';
  String? _terminalError;

  @override
  void initState() {
    super.initState();
    _controller = CodeLineEditingController.fromText('');
  }

  @override
  void dispose() {
    unawaited(_terminalOutputSubscription?.cancel() ?? Future<void>.value());
    if (_isRunning || _isStarting) {
      unawaited(simulator.stopWinMips64());
    }
    _terminalScrollController.dispose();
    _terminalFocusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _runSource() async {
    if (_isRunning || _isStarting || _isStopping) return;
    setState(() {
      _isStarting = true;
      _showTerminal = true;
      _terminalOutput = 'Starting WinMIPS64...';
      _terminalError = null;
    });
    await _terminalOutputSubscription?.cancel();
    _hasTerminalUpdate = false;
    _terminalOutputSubscription = simulator.winMips64TerminalUpdates().listen(
      _handleTerminalOutput,
    );
    final CompilationResult result = await simulator.startWinMips64(
      _controller.text,
    );
    if (!mounted) {
      if (result.success) unawaited(simulator.stopWinMips64());
      return;
    }
    setState(() {
      _isStarting = false;
      _isRunning = result.success;
      _terminalOutput = result.success
          ? (_hasTerminalUpdate ? _terminalOutput : '')
          : result.output;
    });
    if (result.success) {
      _terminalFocusNode.requestFocus();
    } else {
      await _terminalOutputSubscription?.cancel();
      _terminalOutputSubscription = null;
    }
  }

  Future<void> _stopSource() async {
    if (!_isRunning || _isStopping) return;
    setState(() => _isStopping = true);
    final CompilationResult result = await simulator.stopWinMips64();
    if (result.success) {
      await _terminalOutputSubscription?.cancel();
      _terminalOutputSubscription = null;
    }
    if (!mounted) return;
    setState(() {
      _isStopping = false;
      _isRunning = !result.success;
      _terminalError = result.success ? null : result.output;
    });
  }

  void _handleTerminalOutput(String output) {
    if (!mounted || (!_isStarting && !_isRunning) || _isStopping) return;
    _hasTerminalUpdate = true;
    if (output == _terminalOutput) return;
    setState(() => _terminalOutput = output);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_terminalScrollController.hasClients) {
        _terminalScrollController.jumpTo(
          _terminalScrollController.position.maxScrollExtent,
        );
      }
    });
  }

  void _handleTerminalKeyEvent(KeyEvent event) {
    if (!_isRunning ||
        _isStopping ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return;
    }

    final key = event.logicalKey;
    final String? input;
    if (key == LogicalKeyboardKey.backspace) {
      input = '\b';
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      input = '\r';
    } else {
      final character = event.character;
      input =
          character != null &&
              character.isNotEmpty &&
              character.runes.every((rune) => rune >= 0x20)
          ? character
          : null;
    }

    final inputCharacter = input;
    if (inputCharacter == null) return;
    _terminalInputQueue = _terminalInputQueue.then((_) async {
      if (!mounted || !_isRunning || _isStopping) return;
      final result = await simulator.sendWinMips64Input(inputCharacter);
      if (!mounted) return;
      setState(() => _terminalError = result.success ? null : result.output);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('M64Engine'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              key: const ValueKey('runProgramButton'),
              onPressed: _isStarting || _isStopping
                  ? null
                  : _isRunning
                  ? _stopSource
                  : _runSource,
              icon: _isStarting || _isStopping
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(_isRunning ? Icons.stop : Icons.play_arrow),
              label: Text(
                _isStarting
                    ? 'Starting'
                    : _isStopping
                    ? 'Stopping'
                    : _isRunning
                    ? 'Stop Program'
                    : 'Run Program',
              ),
            ),
          ),
        ],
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
          final canvasOrTerminal = _Pane(
            header: _PanelTabs(
              showTerminal: _showTerminal,
              onSelected: (showTerminal) {
                setState(() => _showTerminal = showTerminal);
              },
            ),
            child: _showTerminal
                ? _TerminalPane(
                    output: _terminalOutput,
                    error: _terminalError,
                    inputEnabled: _isRunning && !_isStopping,
                    focusNode: _terminalFocusNode,
                    scrollController: _terminalScrollController,
                    onKeyEvent: _handleTerminalKeyEvent,
                  )
                : const _CanvasPane(),
          );

          return Padding(
            padding: const EdgeInsets.all(12),
            child: constraints.maxWidth < 700
                ? Column(
                    children: [
                      Expanded(child: editor),
                      const SizedBox(height: 12),
                      Expanded(child: canvasOrTerminal),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: editor),
                      const SizedBox(width: 12),
                      Expanded(child: canvasOrTerminal),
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
    return const ColoredBox(
      color: Color(0xFF181818),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              'Canvas',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          ),
          Divider(height: 1, color: _border),
          Expanded(child: SizedBox.expand()),
        ],
      ),
    );
  }
}

class _PanelTabs extends StatelessWidget {
  const _PanelTabs({required this.showTerminal, required this.onSelected});

  final bool showTerminal;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _PanelTab(
          key: const ValueKey('canvasTab'),
          label: 'Canvas',
          icon: Icons.dashboard_outlined,
          selected: !showTerminal,
          onPressed: () => onSelected(false),
        ),
        const SizedBox(width: 4),
        _PanelTab(
          key: const ValueKey('terminalTab'),
          label: 'Terminal',
          icon: Icons.terminal,
          selected: showTerminal,
          onPressed: () => onSelected(true),
        ),
      ],
    );
  }
}

class _PanelTab extends StatelessWidget {
  const _PanelTab({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: selected ? _text : _muted,
        backgroundColor: selected
            ? const Color(0xFF292929)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    );
  }
}

class _TerminalPane extends StatelessWidget {
  const _TerminalPane({
    required this.output,
    required this.error,
    required this.inputEnabled,
    required this.focusNode,
    required this.scrollController,
    required this.onKeyEvent,
  });

  final String output;
  final String? error;
  final bool inputEnabled;
  final FocusNode focusNode;
  final ScrollController scrollController;
  final ValueChanged<KeyEvent> onKeyEvent;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF181818),
      child: Listener(
        onPointerDown: (_) {
          if (inputEnabled) focusNode.requestFocus();
        },
        child: KeyboardListener(
          key: const ValueKey('terminalKeyboardListener'),
          focusNode: focusNode,
          onKeyEvent: onKeyEvent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: const Text(
                  'Terminal',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ),
              const Divider(height: 1, color: _border),
              Expanded(
                child: ColoredBox(
                  color: const Color(0xFF181818),
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          controller: scrollController,
                          padding: const EdgeInsets.all(12),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: SelectableText(
                              output,
                              style: const TextStyle(
                                color: _text,
                                fontFamily: 'Consolas',
                                fontFamilyFallback: ['monospace'],
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              error!,
                              style: const TextStyle(color: Colors.redAccent),
                            ),
                          ),
                        ),
                      const Divider(height: 1, color: _border),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            const Text(
                              '> ',
                              style: TextStyle(
                                color: _muted,
                                fontFamily: 'Consolas',
                              ),
                            ),
                            Expanded(
                              child: Text(
                                inputEnabled
                                    ? 'Type to enter input; press Enter for line input'
                                    : 'Run a program to enter input',
                                style: const TextStyle(
                                  color: _muted,
                                  fontFamily: 'Consolas',
                                  fontFamilyFallback: ['monospace'],
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pane extends StatelessWidget {
  const _Pane({this.title, this.header, required this.child});

  final String? title;
  final Widget? header;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child:
              header ??
              Text(
                title ?? '',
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
