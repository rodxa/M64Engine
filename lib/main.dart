import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:re_editor/re_editor.dart';

import 'compile_result.dart';
import 'canvas_graphics.dart';
import 'project_store.dart';
import 'winmips64_host_stub.dart'
    if (dart.library.io) 'winmips64_host_io.dart'
    as simulator;
import 'M64_language.dart';
import 'simulator_snapshot.dart';

const _background = Color(0xFF151515);
const _panel = Color(0xFF1E1E1E);
const _border = Color(0xFF343434);
const _text = Color(0xFFE0E0E0);
const _muted = Color(0xFF888888);

enum _RightPanelTab { terminal, statistics, cycles, registers, data, canvas }

enum _ProjectAction {
  newProject,
  openProject,
  openRecent,
  revealProjectsFolder,
  save,
  saveAs,
}

enum _UnsavedChoice { save, discard, cancel }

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
  late final ProjectStore _projectStore;
  final ScrollController _terminalScrollController = ScrollController();
  final FocusNode _terminalFocusNode = FocusNode();
  final FocusNode _canvasFocusNode = FocusNode();
  final Map<PhysicalKeyboardKey, String> _heldCanvasCharacters = {};
  final ValueNotifier<SimulatorSnapshot?> _simulatorSnapshot =
      ValueNotifier<SimulatorSnapshot?>(null);
  final ValueNotifier<String> _terminalOutput = ValueNotifier<String>(
    'Run your program to start WinMIPS64.',
  );
  Future<void> _terminalInputQueue = Future<void>.value();
  StreamSubscription<SimulatorSnapshot>? _simulatorUpdateSubscription;
  bool _isRunning = false;
  bool _isStarting = false;
  bool _isStopping = false;
  bool _hasSimulatorUpdate = false;
  bool _isDirty = false;
  String _savedSource = '';
  String? _activeProjectName;
  File? _activeProjectFile;
  _RightPanelTab _selectedTab = _RightPanelTab.terminal;
  String? _terminalError;

  @override
  void initState() {
    super.initState();
    _canvasFocusNode.addListener(_handleCanvasFocusChange);
    _projectStore = ProjectStore.forExecutableDirectory();
    _controller = CodeLineEditingController.fromText('');
    _controller.addListener(_handleEditorChanged);
  }

  @override
  void dispose() {
    _canvasFocusNode.removeListener(_handleCanvasFocusChange);
    unawaited(_simulatorUpdateSubscription?.cancel() ?? Future<void>.value());
    if (_isRunning || _isStarting) {
      unawaited(simulator.stopWinMips64());
    }
    _terminalScrollController.dispose();
    _terminalFocusNode.dispose();
    _canvasFocusNode.dispose();
    _simulatorSnapshot.dispose();
    _terminalOutput.dispose();
    _controller.removeListener(_handleEditorChanged);
    _controller.dispose();
    super.dispose();
  }

  void _handleEditorChanged() {
    final isDirty = _controller.text != _savedSource;
    if (isDirty == _isDirty) return;
    setState(() => _isDirty = isDirty);
  }

  void _showProjectError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Project operation failed: $error')));
  }

  Future<String?> _promptForProjectName({String initialName = ''}) async {
    final nameController = TextEditingController(text: initialName);
    String? validationError;
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            void submit() {
              try {
                Navigator.pop(
                  dialogContext,
                  ProjectStore.normalizeName(nameController.text),
                );
              } on FormatException catch (error) {
                setDialogState(() => validationError = error.message);
              }
            }

            return AlertDialog(
              title: Text(
                initialName.isEmpty ? 'New Project' : 'Save Project As',
              ),
              content: TextField(
                key: const ValueKey('projectNameField'),
                controller: nameController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Project name',
                  suffixText: '.s',
                  errorText: validationError,
                ),
                onSubmitted: (_) => submit(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  key: const ValueKey('confirmProjectNameButton'),
                  onPressed: submit,
                  child: const Text(
                    'Create',
                    style: TextStyle(color: Color.fromARGB(255, 255, 255, 255)),
                  ),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      nameController.dispose();
    }
  }

  Future<bool> _confirmCanReplaceSource() async {
    if (!_isDirty) return true;
    final choice = await showDialog<_UnsavedChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unsaved changes'),
        content: const Text(
          'Save your changes before replacing the current project?',
        ),
        actions: [
          TextButton(
            key: const ValueKey('discardChangesButton'),
            onPressed: () => Navigator.pop(context, _UnsavedChoice.discard),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _UnsavedChoice.cancel),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('saveChangesButton'),
            onPressed: () => Navigator.pop(context, _UnsavedChoice.save),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    return switch (choice) {
      _UnsavedChoice.discard => true,
      _UnsavedChoice.save => _saveCurrentProject(),
      _UnsavedChoice.cancel || null => false,
    };
  }

  Future<void> _createNewProject() async {
    final name = await _promptForProjectName();
    if (!mounted || name == null) return;

    try {
      final projects = await _projectStore.listProjects();
      if (!mounted) return;
      if (projects.any(
        (project) =>
            ProjectStore.projectFileName(project).toLowerCase() ==
            '$name.s'.toLowerCase(),
      )) {
        throw ProjectAlreadyExistsException(name);
      }
      if (!await _confirmCanReplaceSource() || !mounted) return;
      final project = await _projectStore.saveProject(name, '');
      _setCurrentProject(project, '');
    } on FileSystemException catch (error) {
      _showProjectError(error);
    } on ProjectAlreadyExistsException catch (error) {
      _showProjectError(error);
    } on FormatException catch (error) {
      _showProjectError(error);
    }
  }

  Future<void> _openFromExplorer() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: 'Open MIPS64 Project',
        type: FileType.custom,
        allowedExtensions: const ['s'],
        allowMultiple: false,
        lockParentWindow: true,
      );
      if (!mounted || result == null) return;
      if (result.files.isEmpty || result.files.single.path == null) {
        throw const FormatException(
          'The selected project did not include a file path.',
        );
      }

      final project = File(result.files.single.path!);
      if (!project.path.toLowerCase().endsWith('.s')) {
        throw const FormatException('Choose an .s assembly file.');
      }
      final source = await project.readAsString();
      if (!mounted) return;
      final canReplaceSource = await _confirmCanReplaceSource();
      if (!mounted || !canReplaceSource) return;
      _setCurrentProject(project, source);
      if (_projectStore.isManagedProject(project)) {
        await _projectStore.recordRecent(project);
      }
    } on FileSystemException catch (error) {
      _showProjectError(error);
    } on FormatException catch (error) {
      _showProjectError(error);
    } on PlatformException catch (error) {
      _showProjectError(error);
    }
  }

  Future<void> _revealProjectsInExplorer() async {
    if (!Platform.isWindows) {
      _showProjectError(
        UnsupportedError('File Explorer is available only on Windows.'),
      );
      return;
    }

    try {
      await _projectStore.directory.create(recursive: true);
      await Process.start('explorer.exe', [
        _projectStore.directory.path,
      ], mode: ProcessStartMode.detached);
    } on FileSystemException catch (error) {
      _showProjectError(error);
    } on ProcessException catch (error) {
      _showProjectError(error);
    }
  }

  Future<void> _openRecentProject() async {
    try {
      final projects = await _projectStore.recentProjects();
      if (!mounted) return;
      final project = await showDialog<File>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Open Recent Project'),
          content: SizedBox(
            width: 440,
            height: 360,
            child: projects.isEmpty
                ? const Text(
                    'No recent projects found.',
                    key: ValueKey('noProjectsMessage'),
                  )
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final item in projects)
                        ListTile(
                          key: ValueKey(
                            'project-${ProjectStore.projectFileName(item)}',
                          ),
                          leading: const Icon(Icons.code),
                          title: Text(ProjectStore.projectFileName(item)),
                          onTap: () => Navigator.pop(context, item),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      if (project == null) return;
      final source = await project.readAsString();
      if (!mounted) return;
      if (!await _confirmCanReplaceSource() || !mounted) return;
      _setCurrentProject(project, source);
      await _projectStore.recordRecent(project);
    } on FileSystemException catch (error) {
      _showProjectError(error);
    } on FormatException catch (error) {
      _showProjectError(error);
    }
  }

  void _setCurrentProject(File project, String source) {
    _savedSource = source;
    _controller.text = source;
    setState(() {
      _activeProjectFile = project;
      _activeProjectName = ProjectStore.projectName(project);
      _isDirty = false;
    });
  }

  bool _sameFilePath(File first, File second) {
    final firstPath = first.absolute.path;
    final secondPath = second.absolute.path;
    return Platform.isWindows
        ? firstPath.toLowerCase() == secondPath.toLowerCase()
        : firstPath == secondPath;
  }

  Future<bool> _saveCurrentProject() async {
    final activeProject = _activeProjectFile;
    if (activeProject == null) return _saveProjectAs();
    try {
      final isManagedProject = _projectStore.isManagedProject(activeProject);
      final project = isManagedProject
          ? await _projectStore.saveProject(
              _activeProjectName!,
              _controller.text,
              overwrite: true,
            )
          : activeProject;
      if (!isManagedProject) {
        await project.writeAsString(_controller.text, flush: true);
      }
      if (!mounted) return false;
      _savedSource = _controller.text;
      setState(() {
        _activeProjectFile = project;
        _activeProjectName = ProjectStore.projectName(project);
        _isDirty = false;
      });
      return true;
    } on FileSystemException catch (error) {
      _showProjectError(error);
      return false;
    } on FormatException catch (error) {
      _showProjectError(error);
      return false;
    }
  }

  Future<bool> _saveProjectAs() async {
    final initialName = _activeProjectName ?? '';
    final name = await _promptForProjectName(initialName: initialName);
    if (!mounted || name == null) return false;

    try {
      final projects = await _projectStore.listProjects();
      if (!mounted) return false;
      final existing = projects.where(
        (project) =>
            ProjectStore.projectFileName(project).toLowerCase() ==
            '$name.s'.toLowerCase(),
      );
      final existingProject = existing.isEmpty ? null : existing.first;
      final activeProject = _activeProjectFile;
      final isCurrentProject =
          existingProject != null &&
          activeProject != null &&
          _sameFilePath(existingProject, activeProject);
      if (existing.isNotEmpty && !isCurrentProject) {
        final overwrite = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Replace project?'),
            content: Text('$name.s already exists. Replace it?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        );
        if (!mounted) return false;
        if (overwrite != true) return false;
      }

      final project = await _projectStore.saveProject(
        name,
        _controller.text,
        overwrite: existingProject != null,
      );
      if (!mounted) return false;
      _savedSource = _controller.text;
      setState(() {
        _activeProjectFile = project;
        _activeProjectName = ProjectStore.projectName(project);
        _isDirty = false;
      });
      return true;
    } on FileSystemException catch (error) {
      _showProjectError(error);
      return false;
    } on ProjectAlreadyExistsException catch (error) {
      _showProjectError(error);
      return false;
    } on FormatException catch (error) {
      _showProjectError(error);
      return false;
    }
  }

  Future<void> _runSource() async {
    if (_isRunning || _isStarting || _isStopping) return;
    _heldCanvasCharacters.clear();
    _terminalOutput.value = 'Starting WinMIPS64...';
    _simulatorSnapshot.value = null;
    setState(() {
      _isStarting = true;
      _selectedTab = _RightPanelTab.terminal;
      _terminalError = null;
    });
    await _simulatorUpdateSubscription?.cancel();
    _hasSimulatorUpdate = false;
    _simulatorUpdateSubscription = simulator.winMips64SimulatorUpdates().listen(
      _handleSimulatorUpdate,
    );
    final CompilationResult result = await simulator.startWinMips64(
      _controller.text,
    );
    if (!mounted) {
      if (result.success) unawaited(simulator.stopWinMips64());
      return;
    }
    _terminalOutput.value = result.success
        ? (_hasSimulatorUpdate ? _terminalOutput.value : '')
        : result.output;
    setState(() {
      _isStarting = false;
      _isRunning = result.success;
    });
    if (result.success) {
      _terminalFocusNode.requestFocus();
    } else {
      await _simulatorUpdateSubscription?.cancel();
      _simulatorUpdateSubscription = null;
    }
  }

  Future<void> _stopSource() async {
    if (!_isRunning || _isStopping) return;
    _heldCanvasCharacters.clear();
    setState(() => _isStopping = true);
    final CompilationResult result = await simulator.stopWinMips64();
    if (result.success) {
      await _simulatorUpdateSubscription?.cancel();
      _simulatorUpdateSubscription = null;
    }
    if (!mounted) return;
    setState(() {
      _isStopping = false;
      _isRunning = !result.success;
      _terminalError = result.success ? null : result.output;
    });
  }

  void _handleSimulatorUpdate(SimulatorSnapshot snapshot) {
    if (!mounted || (!_isStarting && !_isRunning) || _isStopping) return;
    _hasSimulatorUpdate = true;
    final terminalChanged = snapshot.terminal != _terminalOutput.value;
    _simulatorSnapshot.value = snapshot;
    _terminalOutput.value = snapshot.terminal;
    if (!terminalChanged) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_selectedTab == _RightPanelTab.terminal &&
          _terminalScrollController.hasClients) {
        _terminalScrollController.jumpTo(
          _terminalScrollController.position.maxScrollExtent,
        );
      }
    });
  }

  Widget _buildSnapshotView(
    Widget Function(SimulatorSnapshot? snapshot) builder,
  ) {
    return ValueListenableBuilder<SimulatorSnapshot?>(
      valueListenable: _simulatorSnapshot,
      builder: (context, snapshot, _) => builder(snapshot),
    );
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
    _queueSimulatorInput(inputCharacter);
  }

  KeyEventResult _handleCanvasKeyEvent(FocusNode node, KeyEvent event) {
    if (!_isRunning || _isStopping) {
      return KeyEventResult.ignored;
    }

    if (event is KeyUpEvent) {
      final character = _heldCanvasCharacters.remove(event.physicalKey);
      if (character == null) return KeyEventResult.ignored;
      _queueSimulatorCharacterState(character, false);
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final character =
        _heldCanvasCharacters[event.physicalKey] ?? _canvasCharacter(event);
    if (character == null) return KeyEventResult.ignored;
    if (!_heldCanvasCharacters.containsKey(event.physicalKey)) {
      _heldCanvasCharacters[event.physicalKey] = character;
      _queueSimulatorCharacterState(character, true);
    }
    return KeyEventResult.handled;
  }

  String? _canvasCharacter(KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      return '\r';
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) return '\b';
    if (event.logicalKey == LogicalKeyboardKey.tab) return '\t';
    final character = event.character;
    if (character == null || character.runes.length != 1) return null;
    final rune = character.runes.single;
    if (rune < 0x20 && rune != 8 && rune != 9 && rune != 13) return null;
    return character;
  }

  void _handleCanvasFocusChange() {
    if (_canvasFocusNode.hasFocus) return;
    final heldCharacters = _heldCanvasCharacters.values.toList();
    _heldCanvasCharacters.clear();
    if (!_isRunning || _isStopping) return;
    for (final character in heldCharacters) {
      _queueSimulatorCharacterState(character, false);
    }
  }

  void _queueSimulatorCharacterState(String character, bool isDown) {
    _queueSimulatorAction(
      () => simulator.sendWinMips64CharacterState(character, isDown),
    );
  }

  void _queueSimulatorInput(String input) {
    _queueSimulatorAction(() => simulator.sendWinMips64Input(input));
  }

  void _queueSimulatorAction(Future<CompilationResult> Function() sendInput) {
    _terminalInputQueue = _terminalInputQueue.then((_) async {
      if (!mounted || !_isRunning || _isStopping) return;
      final result = await sendInput();
      if (!mounted) return;
      setState(() => _terminalError = result.success ? null : result.output);
    });
  }

  void _selectPanelTab(_RightPanelTab selectedTab) {
    setState(() => _selectedTab = selectedTab);
    if (selectedTab != _RightPanelTab.canvas) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _selectedTab == _RightPanelTab.canvas) {
        _canvasFocusNode.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final appBarActionStyle = TextButton.styleFrom(
      foregroundColor: _text,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('M64Engine'),
        actions: [
          PopupMenuButton<_ProjectAction>(
            key: const ValueKey('projectMenuButton'),
            tooltip: 'Project',
            icon: const Icon(Icons.more_vert),
            style: appBarActionStyle,
            onSelected: (action) {
              switch (action) {
                case _ProjectAction.newProject:
                  unawaited(_createNewProject());
                  break;
                case _ProjectAction.openProject:
                  unawaited(_openFromExplorer());
                  break;
                case _ProjectAction.openRecent:
                  unawaited(_openRecentProject());
                  break;
                case _ProjectAction.revealProjectsFolder:
                  unawaited(_revealProjectsInExplorer());
                  break;
                case _ProjectAction.save:
                  unawaited(_saveCurrentProject());
                  break;
                case _ProjectAction.saveAs:
                  unawaited(_saveProjectAs());
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                key: ValueKey('newProjectMenuItem'),
                value: _ProjectAction.newProject,
                child: ListTile(
                  leading: Icon(Icons.note_add),
                  title: Text('New Project'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                key: ValueKey('openProjectMenuItem'),
                value: _ProjectAction.openProject,
                child: ListTile(
                  leading: Icon(Icons.folder_open),
                  title: Text('Open Project'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                key: ValueKey('openRecentMenuItem'),
                value: _ProjectAction.openRecent,
                child: ListTile(
                  leading: Icon(Icons.history),
                  title: Text('Open Recent'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                key: ValueKey('revealProjectsFolderMenuItem'),
                value: _ProjectAction.revealProjectsFolder,
                child: ListTile(
                  leading: Icon(Icons.folder_open_outlined),
                  title: Text('Show MyProjects in File Explorer'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                key: ValueKey('saveProjectMenuItem'),
                value: _ProjectAction.save,
                child: ListTile(
                  leading: Icon(Icons.save),
                  title: Text('Save'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                key: ValueKey('saveProjectAsMenuItem'),
                value: _ProjectAction.saveAs,
                child: ListTile(
                  leading: Icon(Icons.save_as),
                  title: Text('Save As'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              key: const ValueKey('runProgramButton'),
              style: appBarActionStyle,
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
          final editor = _EditorPane(
            controller: _controller,
            title: _activeProjectFile == null
                ? 'Code'
                : ProjectStore.projectFileName(_activeProjectFile!),
          );
          final canvasOrTerminal = _Pane(
            header: _PanelTabs(
              selectedTab: _selectedTab,
              onSelected: _selectPanelTab,
            ),
            child: switch (_selectedTab) {
              _RightPanelTab.terminal => ValueListenableBuilder<String>(
                valueListenable: _terminalOutput,
                builder: (context, output, _) => _TerminalPane(
                  output: output,
                  error: _terminalError,
                  inputEnabled: _isRunning && !_isStopping,
                  focusNode: _terminalFocusNode,
                  scrollController: _terminalScrollController,
                  onKeyEvent: _handleTerminalKeyEvent,
                ),
              ),
              _RightPanelTab.statistics => _buildSnapshotView(
                (snapshot) => _StatisticsPane(snapshot: snapshot),
              ),
              _RightPanelTab.cycles => _buildSnapshotView(
                (snapshot) => _CyclesPane(snapshot: snapshot),
              ),
              _RightPanelTab.registers => _buildSnapshotView(
                (snapshot) => _RegistersPane(snapshot: snapshot),
              ),
              _RightPanelTab.data => _buildSnapshotView(
                (snapshot) => _DataPane(snapshot: snapshot),
              ),
              _RightPanelTab.canvas => _buildSnapshotView(
                (snapshot) => Listener(
                  onPointerDown: (_) => _canvasFocusNode.requestFocus(),
                  child: Focus(
                    focusNode: _canvasFocusNode,
                    onKeyEvent: _handleCanvasKeyEvent,
                    child: _CanvasPane(snapshot: snapshot),
                  ),
                ),
              ),
            },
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
  const _EditorPane({required this.controller, required this.title});

  final CodeLineEditingController controller;
  final String title;

  @override
  Widget build(BuildContext context) {
    return _Pane(
      title: title,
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
  const _CanvasPane({required this.snapshot});

  final SimulatorSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    var commands = <CanvasCommand>[];
    String? error;
    try {
      commands = snapshot == null
          ? const []
          : decodeCanvasCommands(snapshot!.data);
    } on FormatException catch (exception) {
      commands = const [];
      error = exception.message;
    }
    final triangleCount = commands.whereType<CanvasTriangle>().length;
    final textCount = commands.whereType<CanvasText>().length;

    return ColoredBox(
      color: const Color(0xFF181818),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Text(
                  'Canvas',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    '$triangleCount triangles · $textCount text · '
                    'WASD · 320×240 · 0x200',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Expanded(
            child: snapshot == null
                ? const _SnapshotPlaceholder()
                : Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _GraphicsCanvasPainter(commands),
                        ),
                      ),
                      if (error != null)
                        Center(
                          child: Text(
                            'Canvas protocol error: $error',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFFF8A80),
                              fontSize: 12,
                            ),
                          ),
                        )
                      else if (commands.isEmpty)
                        const Center(
                          child: Text(
                            'No graphics in the command buffer.',
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _GraphicsCanvasPainter extends CustomPainter {
  _GraphicsCanvasPainter(this.commands);

  final List<CanvasCommand> commands;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFF101820), BlendMode.src);
    final scale = (size.width / canvasWidth).clamp(
      0.0,
      size.height / canvasHeight,
    );
    final offsetX = (size.width - canvasWidth * scale) / 2;
    final offsetY = (size.height - canvasHeight * scale) / 2;
    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.scale(scale);
    final canvasBounds = Rect.fromLTWH(0, 0, canvasWidth, canvasHeight);
    canvas.clipRect(canvasBounds);

    for (final command in commands) {
      if (command case CanvasText text) {
        final textPainter = TextPainter(
          text: TextSpan(
            text: text.text,
            style: TextStyle(
              color: Color(text.color),
              fontSize: text.fontSize.toDouble(),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: canvasWidth);
        textPainter.paint(canvas, Offset(text.x.toDouble(), text.y.toDouble()));
        continue;
      }
      if (command case CanvasTriangle triangle) {
        final first = triangle.transformPoint(triangle.x1, triangle.y1);
        final second = triangle.transformPoint(triangle.x2, triangle.y2);
        final third = triangle.transformPoint(triangle.x3, triangle.y3);
        final path = Path()
          ..moveTo(first.x, first.y)
          ..lineTo(second.x, second.y)
          ..lineTo(third.x, third.y)
          ..close();
        canvas.drawPath(
          path,
          Paint()
            ..color = Color(triangle.color)
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );
      }
    }

    canvas.drawRect(
      canvasBounds.deflate(0.5 / scale),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / scale,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GraphicsCanvasPainter oldDelegate) =>
      oldDelegate.commands != commands;
}

class _PanelTabs extends StatelessWidget {
  const _PanelTabs({required this.selectedTab, required this.onSelected});

  final _RightPanelTab selectedTab;
  final ValueChanged<_RightPanelTab> onSelected;

  @override
  Widget build(BuildContext context) {
    const tabs = [
      (tab: _RightPanelTab.terminal, label: 'Terminal', icon: Icons.terminal),
      (
        tab: _RightPanelTab.statistics,
        label: 'Statistics',
        icon: Icons.bar_chart,
      ),
      (tab: _RightPanelTab.cycles, label: 'Cycles', icon: Icons.timeline),
      (tab: _RightPanelTab.registers, label: 'Registers', icon: Icons.memory),
      (tab: _RightPanelTab.data, label: 'Data', icon: Icons.storage),
      (
        tab: _RightPanelTab.canvas,
        label: 'Canvas',
        icon: Icons.dashboard_outlined,
      ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var index = 0; index < tabs.length; index++) ...[
            if (index != 0) const SizedBox(width: 4),
            _PanelTab(
              key: ValueKey('${tabs[index].label.toLowerCase()}Tab'),
              label: tabs[index].label,
              icon: tabs[index].icon,
              selected: selectedTab == tabs[index].tab,
              onPressed: () => onSelected(tabs[index].tab),
            ),
          ],
        ],
      ),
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

class _StatisticsPane extends StatelessWidget {
  const _StatisticsPane({required this.snapshot});

  final SimulatorSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final statistics = snapshot?.statistics;
    return _SnapshotPane(
      title: 'Statistics',
      child: statistics == null
          ? const _SnapshotPlaceholder()
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _MetricRow('Cycles', '${statistics.cycles}'),
                _MetricRow('Instructions', '${statistics.instructions}'),
                _MetricRow('Cycles per instruction', statistics.cpi ?? '—'),
                _MetricRow('Loads', '${statistics.loads}'),
                _MetricRow('Stores', '${statistics.stores}'),
                _MetricRow('RAW stalls', '${statistics.rawStalls}'),
                _MetricRow('WAW stalls', '${statistics.wawStalls}'),
                _MetricRow('WAR stalls', '${statistics.warStalls}'),
                _MetricRow(
                  'Structural stalls',
                  '${statistics.structuralStalls}',
                ),
                _MetricRow(
                  'Branch taken stalls',
                  '${statistics.branchTakenStalls}',
                ),
                _MetricRow(
                  'Branch misprediction stalls',
                  '${statistics.branchMispredictionStalls}',
                ),
                _MetricRow('Code size', '${statistics.codeSize} bytes'),
              ],
            ),
    );
  }
}

class _RegistersPane extends StatelessWidget {
  const _RegistersPane({required this.snapshot});

  final SimulatorSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final registers = snapshot;
    return _SnapshotPane(
      title: 'Registers',
      child: registers == null
          ? const _SnapshotPlaceholder()
          : ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              itemCount: 32,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: _border),
              itemBuilder: (context, index) => SizedBox(
                height: 32,
                child: Row(
                  children: [
                    Expanded(
                      child: _RegisterValue(
                        name: 'R$index',
                        value: registers.integerRegisters[index],
                      ),
                    ),
                    Expanded(
                      child: _RegisterValue(
                        name: 'F$index',
                        value: registers.floatingRegisters[index],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _DataPane extends StatelessWidget {
  const _DataPane({required this.snapshot});

  final SimulatorSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final words = snapshot?.data;
    return _SnapshotPane(
      title: 'Data Memory',
      child: words == null
          ? const _SnapshotPlaceholder()
          : ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              itemCount: words.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: _border),
              itemBuilder: (context, index) {
                final word = words[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 76,
                            child: Text(
                              '0x${word.address.toRadixString(16).padLeft(8, '0')}',
                              style: _monoStyle(color: _muted),
                            ),
                          ),
                          Expanded(
                            child: SelectableText(
                              word.value,
                              style: _monoStyle(color: _text),
                            ),
                          ),
                        ],
                      ),
                      if (word.label.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3, left: 76),
                          child: Text(
                            word.label.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _muted, fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _CyclesPane extends StatefulWidget {
  const _CyclesPane({required this.snapshot});

  final SimulatorSnapshot? snapshot;

  @override
  State<_CyclesPane> createState() => _CyclesPaneState();
}

class _CyclesPaneState extends State<_CyclesPane> {
  final ScrollController _horizontalController = ScrollController();
  final ScrollController _verticalController = ScrollController();
  final ScrollController _instructionController = ScrollController();
  bool _synchronizingVerticalScroll = false;

  @override
  void initState() {
    super.initState();
    _verticalController.addListener(_syncInstructionScroll);
    _instructionController.addListener(_syncCycleScroll);
  }

  @override
  void dispose() {
    _verticalController.removeListener(_syncInstructionScroll);
    _instructionController.removeListener(_syncCycleScroll);
    _horizontalController.dispose();
    _verticalController.dispose();
    _instructionController.dispose();
    super.dispose();
  }

  void _syncInstructionScroll() {
    _syncVerticalScroll(_verticalController, _instructionController);
  }

  void _syncCycleScroll() {
    _syncVerticalScroll(_instructionController, _verticalController);
  }

  void _syncVerticalScroll(ScrollController source, ScrollController target) {
    if (_synchronizingVerticalScroll ||
        !source.hasClients ||
        !target.hasClients) {
      return;
    }

    final targetOffset = source.offset
        .clamp(0.0, target.position.maxScrollExtent)
        .toDouble();
    if ((target.offset - targetOffset).abs() < 0.5) return;

    _synchronizingVerticalScroll = true;
    target.jumpTo(targetOffset);
    _synchronizingVerticalScroll = false;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.snapshot;
    if (state == null) {
      return const _SnapshotPane(
        title: 'Pipeline Cycles',
        child: _SnapshotPlaceholder(),
      );
    }

    const visibleCycleCount = 24;
    final firstCycle = (state.statistics.cycles - visibleCycleCount + 1).clamp(
      0,
      state.statistics.cycles,
    );
    final cycleNumbers = [
      for (var cycle = firstCycle; cycle <= state.statistics.cycles; cycle++)
        cycle,
    ];
    final cycleColumnCharacters = state.statistics.cycles.toString().length > 6
        ? state.statistics.cycles.toString().length
        : 6;
    final timelineWidth = cycleNumbers.length * cycleColumnCharacters * 7.2;

    return _SnapshotPane(
      title: 'Pipeline Cycles',
      child: state.cycles.isEmpty
          ? const _SnapshotPlaceholder()
          : LayoutBuilder(
              builder: (context, constraints) {
                return ScrollConfiguration(
                  behavior: ScrollConfiguration.of(
                    context,
                  ).copyWith(scrollbars: false),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 190,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _CycleAddress('Instruction', isHeader: true),
                            const Divider(height: 1, color: _border),
                            Expanded(
                              child: ListView.builder(
                                controller: _instructionController,
                                itemCount: state.cycles.length,
                                itemBuilder: (context, index) {
                                  final instruction = state.cycles[index];
                                  return _CycleAddress(
                                    instruction.instruction.isEmpty
                                        ? '(unknown)'
                                        : instruction.instruction,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: Color(0xFF555555),
                      ),
                      Expanded(
                        child: Scrollbar(
                          key: const ValueKey('cyclesVerticalScrollbar'),
                          controller: _verticalController,
                          thumbVisibility: true,
                          notificationPredicate: (notification) =>
                              notification.metrics.axis == Axis.vertical,
                          child: Scrollbar(
                            key: const ValueKey('cyclesHorizontalScrollbar'),
                            controller: _horizontalController,
                            thumbVisibility: true,
                            notificationPredicate: (notification) =>
                                notification.metrics.axis == Axis.horizontal,
                            child: SingleChildScrollView(
                              controller: _horizontalController,
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: timelineWidth,
                                height: constraints.maxHeight,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _CycleRow(
                                      columnCharacters: cycleColumnCharacters,
                                      stageValues: [
                                        for (final cycle in cycleNumbers)
                                          '$cycle',
                                      ],
                                      isHeader: true,
                                    ),
                                    const Divider(height: 1, color: _border),
                                    Expanded(
                                      child: ListView.builder(
                                        controller: _verticalController,
                                        itemCount: state.cycles.length,
                                        itemBuilder: (context, index) {
                                          final instruction =
                                              state.cycles[index];
                                          return _CycleRow(
                                            columnCharacters:
                                                cycleColumnCharacters,
                                            stageValues: [
                                              for (final cycle in cycleNumbers)
                                                _cycleStageAt(
                                                  instruction,
                                                  cycle,
                                                ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

String _cycleStageAt(SimulatorInstructionCycles instruction, int cycle) {
  final index = cycle - instruction.stageStartCycle;
  if (index < 0 || index >= instruction.stages.length) return '';
  final entry = instruction.stages[index];
  if (entry.cause == 1) return 'RAW';
  if (entry.cause == 2) return 'WAW';
  if (entry.cause == 5) return 'STR';
  if (entry.cause == 6) return 'WAR';
  return switch (entry.stage) {
    1 => 'IF',
    2 => 'ID',
    3 => 'EX',
    4 => 'A${entry.substage}',
    5 => 'M${entry.substage}',
    6 => 'DIV',
    7 => 'MEM',
    8 => 'WB',
    _ => '',
  };
}

class _CycleRow extends StatelessWidget {
  const _CycleRow({
    required this.columnCharacters,
    required this.stageValues,
    this.isHeader = false,
  });

  final int columnCharacters;
  final List<String> stageValues;
  final bool isHeader;

  @override
  Widget build(BuildContext context) {
    final color = isHeader ? _muted : _text;
    final row = StringBuffer();
    for (final value in stageValues) {
      row.write(value.padRight(columnCharacters));
    }
    return SizedBox(
      height: 30,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          row.toString(),
          maxLines: 1,
          softWrap: false,
          style: _monoStyle(color: color, fontSize: 11),
        ),
      ),
    );
  }
}

class _CycleAddress extends StatelessWidget {
  const _CycleAddress(this.address, {this.isHeader = false});

  final String address;
  final bool isHeader;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          address,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _monoStyle(color: isHeader ? _muted : _text, fontSize: 11),
        ),
      ),
    );
  }
}

class _SnapshotPane extends StatelessWidget {
  const _SnapshotPane({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF181818),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              title,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
          const Divider(height: 1, color: _border),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _SnapshotPlaceholder extends StatelessWidget {
  const _SnapshotPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        'Run a program to view simulator state.',
        style: TextStyle(color: _muted, fontSize: 12),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: _muted)),
          ),
          const SizedBox(width: 8),
          Text(value, style: _monoStyle(color: _text)),
        ],
      ),
    );
  }
}

class _RegisterValue extends StatelessWidget {
  const _RegisterValue({required this.name, required this.value});

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 32,
          child: Text(name, style: _monoStyle(color: _muted)),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: _monoStyle(color: _text, fontSize: 11),
          ),
        ),
      ],
    );
  }
}

TextStyle _monoStyle({required Color color, double fontSize = 12}) {
  return TextStyle(
    color: color,
    fontFamily: 'Consolas',
    fontFamilyFallback: const ['monospace'],
    fontSize: fontSize,
  );
}

class _TerminalOutput extends StatefulWidget {
  const _TerminalOutput({required this.output, required this.cursorEnabled});

  final String output;
  final bool cursorEnabled;

  @override
  State<_TerminalOutput> createState() => _TerminalOutputState();
}

class _TerminalOutputState extends State<_TerminalOutput> {
  Timer? _cursorTimer;
  bool _cursorVisible = false;

  @override
  void initState() {
    super.initState();
    _updateCursor(widget.cursorEnabled);
  }

  @override
  void didUpdateWidget(covariant _TerminalOutput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cursorEnabled != widget.cursorEnabled) {
      _updateCursor(widget.cursorEnabled);
    }
  }

  void _updateCursor(bool enabled) {
    _cursorTimer?.cancel();
    _cursorVisible = enabled;
    if (enabled) {
      _cursorTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
        setState(() => _cursorVisible = !_cursorVisible);
      });
    }
  }

  @override
  void dispose() {
    _cursorTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SelectableText.rich(
      TextSpan(
        style: const TextStyle(
          color: _text,
          fontFamily: 'Consolas',
          fontFamilyFallback: ['monospace'],
          fontSize: 13,
          height: 1.5,
        ),
        children: [
          TextSpan(text: widget.output),
          TextSpan(
            text: '_',
            style: TextStyle(
              color: _cursorVisible ? _text : Colors.transparent,
            ),
          ),
        ],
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
                            child: _TerminalOutput(
                              output: output,
                              cursorEnabled: inputEnabled,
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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
