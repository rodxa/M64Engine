import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m64_engine/project_store.dart';

void main() {
  late Directory projectsDirectory;
  late ProjectStore store;

  setUp(() async {
    projectsDirectory = await Directory.systemTemp.createTemp(
      'm64-engine-project-store-',
    );
    store = ProjectStore(directory: projectsDirectory);
  });

  tearDown(() async {
    if (await projectsDirectory.exists()) {
      await projectsDirectory.delete(recursive: true);
    }
  });

  test('saves assembly projects and returns them in the recent list', () async {
    final project = await store.saveProject('Demo', '.text\n');

    expect(await project.readAsString(), '.text\n');
    expect(project.parent.path, projectsDirectory.path);
    expect((await store.recentProjects()).single.path, project.path);
    expect(
      await File(
        '${projectsDirectory.path}${Platform.pathSeparator}.recent-projects.json',
      ).exists(),
      isFalse,
    );
  });

  test('keeps recent projects unique and most-recent-first', () async {
    final first = await store.saveProject('First', 'first');
    final second = await store.saveProject('Second', 'second');
    await first.setLastAccessed(DateTime(2020));
    await second.setLastAccessed(DateTime(2021));
    await store.recordRecent(first);

    expect(
      (await store.recentProjects())
          .map((project) => project.uri.pathSegments.last)
          .toList(),
      ['First.s', 'Second.s'],
    );
  });

  test('refuses overwrite unless it is explicitly confirmed', () async {
    await store.saveProject('Demo', 'original');

    await expectLater(
      store.saveProject('Demo', 'replacement'),
      throwsA(isA<ProjectAlreadyExistsException>()),
    );
    await store.saveProject('Demo', 'replacement', overwrite: true);

    expect(
      await File(
        '${projectsDirectory.path}${Platform.pathSeparator}Demo.s',
      ).readAsString(),
      'replacement',
    );
  });

  test('rejects project names that could escape the project folder', () {
    expect(
      () => ProjectStore.normalizeName('..\\outside'),
      throwsFormatException,
    );
    expect(() => ProjectStore.normalizeName('CON'), throwsFormatException);
    expect(
      () => ProjectStore.normalizeName('CON.backup'),
      throwsFormatException,
    );
    expect(ProjectStore.normalizeName('  Demo.s  '), 'Demo');
  });

  test('lists project names beginning with a period', () async {
    final project = await store.saveProject('.hidden', 'source');

    expect((await store.listProjects()).single.path, project.path);
  });

  test('identifies only files directly inside the managed project folder', () {
    final managedProject = File(
      '${projectsDirectory.path}${Platform.pathSeparator}Demo.s',
    );
    final externalProject = File(
      '${projectsDirectory.parent.path}${Platform.pathSeparator}Demo.s',
    );

    expect(store.isManagedProject(managedProject), isTrue);
    expect(store.isManagedProject(externalProject), isFalse);
  });

  test('keeps renamed files in recents without a filename index', () async {
    final original = await store.saveProject('Original', 'source');
    final renamed = await original.rename(
      '${projectsDirectory.path}${Platform.pathSeparator}Renamed.s',
    );

    expect((await store.recentProjects()).single.path, renamed.path);
  });
}
