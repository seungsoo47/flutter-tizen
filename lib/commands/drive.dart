// Copyright 2020 Samsung Electronics Co., Ltd. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:args/args.dart';
import 'package:flutter_tools/src/base/common.dart';
import 'package:flutter_tools/src/base/file_system.dart';
import 'package:flutter_tools/src/commands/drive.dart';
import 'package:flutter_tools/src/globals.dart' as globals;
import 'package:flutter_tools/src/runner/flutter_command.dart';

import '../tizen_cache.dart';
import '../tizen_plugins.dart';

class TizenDriveCommand extends DriveCommand with DartPluginRegistry, TizenRequiredArtifacts {
  TizenDriveCommand({
    required super.buildSystem,
    required super.buildTargets,
    required super.toolContext,
    super.verboseHelp,
  });

  ArgResults? _argResults;
  late String _userTargetFile;

  @override
  ArgResults? get argResults => _argResults ?? super.argResults;

  /// [DriveCommand] derives the default `--driver` from [targetFile], which
  /// [DartPluginRegistry] replaces with `generated_main.dart`. Derive it here,
  /// while [targetFile] is still the user's target. [ArgResults.arguments]
  /// can't be re-parsed because it also contains global options.
  @override
  Future<FlutterCommandResult> verifyThenRunCommand(String? commandPath) {
    _userTargetFile = targetFile;
    final ArgResults results = super.argResults!;
    _argResults =
        results['driver'] == null ? _DriverArgResults(results, _defaultDriverFile()) : null;
    return super.verifyThenRunCommand(commandPath);
  }

  /// [DriveCommand.runCommand] gives this hint only when [targetFile] is in
  /// `test_driver`, which is never true for `generated_main.dart`. Give it
  /// here when [DartPluginRegistry] has replaced the user's target.
  ///
  /// Source: [DriveCommand.runCommand] in `drive.dart`
  @override
  Future<FlutterCommandResult> runCommand() async {
    final FileSystem fs = globals.fs;
    if (targetFile != _userTargetFile &&
        fs.path.isWithin('test_driver', _userTargetFile) &&
        await fs.type(stringArg('driver')!) != FileSystemEntityType.file) {
      globals.printError(
        'The file path passed to --target should be an app entrypoint that '
        'contains a "main()". Did you mean "flutter drive --driver $_userTargetFile"?',
      );
    }
    return super.runCommand();
  }

  /// Source: [DriveCommand._getTestFile] in `drive.dart`
  String _defaultDriverFile() {
    final FileSystem fs = globals.fs;
    String appFile = fs.path.normalize(targetFile);
    final String packageDir = fs.currentDirectory.path;
    if (!fs.path.isRelative(appFile)) {
      if (!fs.path.isWithin(packageDir, appFile)) {
        globals
            .printError('Application file $appFile is outside the package directory $packageDir');
        throwToolExit(null);
      }
      appFile = fs.path.relative(appFile, from: packageDir);
    }

    final List<String> parts = fs.path.split(appFile);
    if (parts.length < 2) {
      globals.printError(
        'Application file $appFile must reside in one of the sub-directories '
        'of the package structure, not in the root directory.',
      );
      throwToolExit(null);
    }

    final String pathWithNoExtension = fs.path.withoutExtension(
      fs.path.joinAll(<String>[packageDir, 'test_driver', ...parts.skip(1)]),
    );
    return '${pathWithNoExtension}_test${fs.path.extension(appFile)}';
  }
}

/// Reports [_driver] as the `--driver` value and delegates everything else.
class _DriverArgResults implements ArgResults {
  _DriverArgResults(this._results, this._driver);

  final ArgResults _results;
  final String _driver;

  @override
  dynamic operator [](String name) => name == 'driver' ? _driver : _results[name];

  @override
  String? option(String name) => name == 'driver' ? _driver : _results.option(name);

  @override
  bool wasParsed(String name) => name == 'driver' || _results.wasParsed(name);

  @override
  bool flag(String name) => _results.flag(name);

  @override
  List<String> multiOption(String name) => _results.multiOption(name);

  @override
  Iterable<String> get options => _results.options;

  @override
  String? get name => _results.name;

  @override
  ArgResults? get command => _results.command;

  @override
  List<String> get rest => _results.rest;

  @override
  List<String> get arguments => _results.arguments;
}
