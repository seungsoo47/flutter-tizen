// Copyright 2026 Samsung Electronics Co., Ltd. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:file/memory.dart';
import 'package:flutter_tizen/commands/drive.dart';
import 'package:flutter_tools/src/base/file_system.dart';
import 'package:flutter_tools/src/build_system/build_system.dart';
import 'package:flutter_tools/src/cache.dart';
import 'package:flutter_tools/src/isolated/build_targets.dart';

import '../src/common.dart';
import '../src/context.dart';
import '../src/fakes.dart';
import '../src/package_config.dart';
import '../src/test_build_system.dart';
import '../src/test_flutter_command_runner.dart';

void main() {
  late FileSystem fileSystem;

  setUpAll(() {
    Cache.disableLocking();
  });

  setUp(() {
    fileSystem = MemoryFileSystem.test();
    fileSystem.file('pubspec.yaml').writeAsStringSync('name: my_app\n');
    fileSystem.file('lib/main.dart').createSync(recursive: true);
    fileSystem.file('test_driver/app.dart').createSync(recursive: true);
    fileSystem.file('tizen/tizen-manifest.xml').createSync(recursive: true);
    writePackageConfigFiles(mainLibName: 'my_app', directory: fileSystem.currentDirectory);
  });

  testUsingContext('Derives the default driver from the user target', () async {
    final command = TizenDriveCommand(
      buildSystem: TestBuildSystem.all(BuildResult(success: true)),
      buildTargets: const BuildTargetsImpl(),
      toolContext: const DelegatingToolContext(),
    );

    await expectLater(
      () => createTestCommandRunner(command).run(<String>[
        'drive',
        '--no-pub',
        '--target=test_driver/app.dart',
      ]),
      throwsToolExit(message: 'Test file not found: /test_driver/app_test.dart'),
    );
    expect(fileSystem.file('tizen/flutter/generated_main.dart').existsSync(), isTrue);
  }, overrides: <Type, Generator>{
    FileSystem: () => fileSystem,
    ProcessManager: () => FakeProcessManager.any(),
  }, testOn: 'posix');

  testUsingContext('Suggests --driver when the target is in test_driver', () async {
    final command = TizenDriveCommand(
      buildSystem: TestBuildSystem.all(BuildResult(success: true)),
      buildTargets: const BuildTargetsImpl(),
      toolContext: const DelegatingToolContext(),
    );
    fileSystem.file('test_driver/app_test.dart').createSync();

    await expectLater(
      () => createTestCommandRunner(command).run(<String>[
        'drive',
        '--no-pub',
        '--target=test_driver/app_test.dart',
      ]),
      throwsToolExit(message: 'Test file not found: /test_driver/app_test_test.dart'),
    );
    expect(
      testLogger.errorText,
      contains('Did you mean "flutter drive --driver test_driver/app_test.dart"?'),
    );
  }, overrides: <Type, Generator>{
    FileSystem: () => fileSystem,
    ProcessManager: () => FakeProcessManager.any(),
  }, testOn: 'posix');

  testUsingContext('Suggests --driver only once without a Tizen project', () async {
    final command = TizenDriveCommand(
      buildSystem: TestBuildSystem.all(BuildResult(success: true)),
      buildTargets: const BuildTargetsImpl(),
      toolContext: const DelegatingToolContext(),
    );
    fileSystem.directory('tizen').deleteSync(recursive: true);
    fileSystem.file('test_driver/app_test.dart').createSync();

    await expectLater(
      () => createTestCommandRunner(command).run(<String>[
        'drive',
        '--no-pub',
        '--target=test_driver/app_test.dart',
      ]),
      throwsToolExit(message: 'Test file not found: /test_driver/app_test_test.dart'),
    );
    expect('Did you mean'.allMatches(testLogger.errorText), hasLength(1));
  }, overrides: <Type, Generator>{
    FileSystem: () => fileSystem,
    ProcessManager: () => FakeProcessManager.any(),
  }, testOn: 'posix');

  testUsingContext('Validates imports of the default driver', () async {
    final command = TizenDriveCommand(
      buildSystem: TestBuildSystem.all(BuildResult(success: true)),
      buildTargets: const BuildTargetsImpl(),
      toolContext: const DelegatingToolContext(),
    );
    fileSystem
        .file('test_driver/app_test.dart')
        .writeAsStringSync("import 'package:flutter/material.dart';\n");

    await expectLater(
      () => createTestCommandRunner(command).run(<String>[
        'drive',
        '--no-pub',
        'test_driver/app.dart',
      ]),
      throwsToolExit(
          message: 'flutter_driver test "/test_driver/app_test.dart" has invalid imports'),
    );
  }, overrides: <Type, Generator>{
    FileSystem: () => fileSystem,
    ProcessManager: () => FakeProcessManager.any(),
  }, testOn: 'posix');
}
