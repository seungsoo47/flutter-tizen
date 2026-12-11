// Copyright 2026 Samsung Electronics Co., Ltd. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:file_testing/file_testing.dart';
import 'package:flutter_tizen/commands/packages.dart';
import 'package:flutter_tools/src/base/file_system.dart';
import 'package:flutter_tools/src/cache.dart';
import 'package:flutter_tools/src/globals.dart' as globals;

import '../src/common.dart';
import '../src/context.dart';
import '../src/fakes.dart';
import '../src/package_config.dart';
import '../src/test_flutter_command_runner.dart';

void main() {
  setUpAll(Cache.disableLocking);

  void createTizenApp(Directory directory, String name, {bool workspaceMember = false}) {
    directory.childFile('tizen/Runner.csproj').createSync(recursive: true);
    directory.childFile('pubspec.yaml')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        "name: $name\nenvironment:\n  sdk: '^3.6.0'\n"
        '${workspaceMember ? 'resolution: workspace\n' : ''}'
        'dependencies:\n  flutter:\n    sdk: flutter\n',
      );
  }

  Directory createProjectDirectory(String name) {
    final Directory project = globals.fs.systemTempDirectory.createTempSync(name);
    addTearDown(() => tryToDelete(project));
    createTizenApp(project, name);
    writePackageConfigFiles(directory: project, mainLibName: name);
    return project;
  }

  Future<void> pub(List<String> args) async {
    final command = TizenPackagesCommand(
      buildSystem: globals.buildSystem,
      toolContext: const DelegatingToolContext(),
    );
    await createTestCommandRunner(command).run(<String>['pub', ...args]);
  }

  const registrant = 'tizen/flutter/GeneratedPluginRegistrant.cs';

  testUsingContext('pub get generates Tizen files only in the last --directory', () async {
    final Directory first = createProjectDirectory('first');
    final Directory second = createProjectDirectory('second');
    await pub(<String>['get', '--offline', '-C${first.path}', '--directory=${second.path}']);
    expect(first.childFile(registrant), isNot(exists));
    expect(second.childFile(registrant), exists);
  });

  testUsingContext('pub get generates Tizen files in the example app', () async {
    final Directory project = createProjectDirectory('host');
    final Directory example = project.childDirectory('example');
    createTizenApp(example, 'host_example');
    await pub(<String>['get', '--offline', '--no-example', '-C${project.path}']);
    expect(project.childFile(registrant), exists);
    expect(example.childFile(registrant), isNot(exists));
    await pub(<String>['get', '--offline', '-C${project.path}']);
    expect(example.childFile(registrant), exists);
  });

  testUsingContext('pub get generates Tizen files in workspace packages using Flutter', () async {
    final Directory workspace = globals.fs.systemTempDirectory.createTempSync('workspace');
    addTearDown(() => tryToDelete(workspace));
    // A plain Dart workspace root with a stray tizen directory.
    workspace.childFile('tizen/Runner.csproj').createSync(recursive: true);
    workspace.childFile('pubspec.yaml').writeAsStringSync(
          "name: workspace\nenvironment:\n  sdk: '^3.6.0'\nworkspace:\n  - app\n",
        );
    final Directory app = workspace.childDirectory('app');
    createTizenApp(app, 'app', workspaceMember: true);
    await pub(<String>['get', '--offline', '-C${workspace.path}']);
    expect(workspace.childFile(registrant), isNot(exists));
    expect(app.childFile(registrant), exists);
  });
}
