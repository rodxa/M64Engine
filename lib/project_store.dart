import 'dart:io';

class ProjectAlreadyExistsException implements Exception {
  const ProjectAlreadyExistsException(this.name);

  final String name;

  @override
  String toString() => 'A project named "$name" already exists.';
}

class ProjectStore {
  ProjectStore({required this.directory});

  factory ProjectStore.forExecutableDirectory() {
    final executableDirectory = File(Platform.resolvedExecutable).parent;
    return ProjectStore(
      directory: Directory(
        '${executableDirectory.path}${Platform.pathSeparator}MyProjects',
      ),
    );
  }

  final Directory directory;

  static const int _maxRecentProjects = 10;

  static String normalizeName(String input) {
    var name = input.trim();
    if (name.toLowerCase().endsWith('.s')) {
      name = name.substring(0, name.length - 2);
    }

    final reservedNames = RegExp(
      r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\..*)?$',
      caseSensitive: false,
    );
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.endsWith('.') ||
        name.endsWith(' ') ||
        !RegExp(r'^[A-Za-z0-9 _.-]+$').hasMatch(name) ||
        reservedNames.hasMatch(name)) {
      throw const FormatException(
        'Use letters, numbers, spaces, hyphens, underscores, and periods. '
        'The name cannot end in a period or space.',
      );
    }
    return name;
  }

  Future<List<File>> listProjects() async {
    await directory.create(recursive: true);
    final projects = await directory
        .list(followLinks: false)
        .where(
          (entity) =>
              entity is File && entity.path.toLowerCase().endsWith('.s'),
        )
        .cast<File>()
        .toList();
    projects.sort(
      (a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()),
    );
    return projects;
  }

  Future<File> saveProject(
    String inputName,
    String source, {
    bool overwrite = false,
  }) async {
    final name = normalizeName(inputName);
    await directory.create(recursive: true);
    final existingProjects = await listProjects();
    final existing = existingProjects.where(
      (file) => _projectName(file).toLowerCase() == name.toLowerCase(),
    );
    final matchingProject = existing.isEmpty ? null : existing.first;
    if (matchingProject != null && !overwrite) {
      throw ProjectAlreadyExistsException(name);
    }

    final file =
        matchingProject ??
        File('${directory.path}${Platform.pathSeparator}$name.s');
    await file.writeAsString(source, flush: true);
    await recordRecent(file);
    return file;
  }

  Future<List<File>> recentProjects() async {
    final projects = await listProjects();
    final projectsWithAccessTime = await Future.wait(
      projects.map(
        (project) async =>
            (project: project, accessed: (await project.stat()).accessed),
      ),
    );
    projectsWithAccessTime.sort((a, b) => b.accessed.compareTo(a.accessed));
    return projectsWithAccessTime
        .take(_maxRecentProjects)
        .map((entry) => entry.project)
        .toList();
  }

  Future<void> recordRecent(File project) async {
    if (!isManagedProject(project)) {
      throw ArgumentError.value(
        project,
        'project',
        'Must be inside MyProjects',
      );
    }
    await project.setLastAccessed(DateTime.now());
  }

  bool isManagedProject(File project) {
    final projectsPath = directory.absolute.path;
    final projectPath = project.absolute.parent.path;
    return Platform.isWindows
        ? projectsPath.toLowerCase() == projectPath.toLowerCase()
        : projectsPath == projectPath;
  }

  static String _projectName(File file) {
    final fileName = projectFileName(file);
    return fileName.substring(0, fileName.length - 2);
  }

  static String projectFileName(File file) =>
      file.path.split(Platform.pathSeparator).last;

  static String projectName(File file) => _projectName(file);
}
