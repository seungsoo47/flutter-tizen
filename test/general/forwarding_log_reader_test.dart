// Copyright 2021 Samsung Electronics Co., Ltd. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_tizen/forwarding_log_reader.dart';
import 'package:flutter_tools/src/base/logger.dart';
import 'package:flutter_tools/src/device.dart';
import 'package:flutter_tools/src/device_port_forwarder.dart';
import 'package:test/fake.dart';

import '../src/common.dart';
import '../src/context.dart';

void main() {
  late BufferLogger logger;
  late Device device;

  setUp(() {
    logger = BufferLogger.test();
    device = _FakeDevice();
  });

  testUsingContext('Can receive message from the device logger', () async {
    final ForwardingLogReader logReader = await ForwardingLogReader.createLogReader(
      device,
      socketFactory: (String host, int port) async => _FakeWorkingSocket('Message'),
    );
    await logReader.start();

    expect(logReader.hostPort, isNotNull);
    expect(await logReader.logLines.first, equals('Message'));
  });

  testUsingContext('Can receive lines split across socket reads', () async {
    final List<int> bytes = utf8.encode('ACCEPTED[I] 한글\n[I]   indented\n');
    final ForwardingLogReader logReader = await ForwardingLogReader.createLogReader(
      device,
      socketFactory: (String host, int port) async => _FakeWorkingSocket.fromChunks(<List<int>>[
        // Split in the middle of a multi-byte character, and before a space.
        bytes.sublist(0, 13),
        bytes.sublist(13, 22),
        bytes.sublist(22),
      ]),
    );
    final Future<List<String>> lines = logReader.logLines.take(2).toList();
    await logReader.start();

    expect(await lines, equals(<String>['[I] 한글', '[I]   indented']));
  });

  testUsingContext('Flushes an incomplete line on a socket error', () async {
    final chunks = StreamController<Uint8List>();
    final ForwardingLogReader logReader = await ForwardingLogReader.createLogReader(
      device,
      socketFactory: (String host, int port) async => _FakeWorkingSocket.fromStream(chunks.stream),
    );
    final Future<String> line = logReader.logLines.first;
    chunks.add(utf8.encode('ACCEPTED[I] incomplete'));
    await logReader.start();
    chunks.addError(const SocketException('Connection reset by peer'));

    expect(await line, equals('[I] incomplete'));
    expect(logger.errorText, contains('Connection reset by peer'));
  }, overrides: <Type, Generator>{
    Logger: () => logger,
  });

  testUsingContext('Can be disposed before an incomplete line is flushed', () async {
    final chunks = StreamController<Uint8List>();
    final ForwardingLogReader logReader = await ForwardingLogReader.createLogReader(
      device,
      socketFactory: (String host, int port) async => _FakeWorkingSocket.fromStream(chunks.stream),
    );
    chunks.add(utf8.encode('ACCEPTED[I] incomplete'));
    await logReader.start();

    final Future<List<String>> lines = logReader.logLines.toList();
    logReader.dispose();
    await chunks.close();
    await pumpEventQueue();

    expect(await lines, isEmpty);
  });

  testUsingContext('The device logger is unresponsive', () async {
    final ForwardingLogReader logReader = await ForwardingLogReader.createLogReader(
      device,
      socketFactory: (String host, int port) async => _FakeNoResponseSocket(),
    );
    FakeAsync().run((FakeAsync time) {
      unawaited(logReader.start());

      time.elapse(const Duration(seconds: 5));
      expect(logger.errorText, isEmpty);

      time.elapse(const Duration(seconds: 20));
      expect(
        logger.errorText,
        contains('Connecting to the device logger is taking longer than expected'),
      );

      time.elapse(const Duration(seconds: 20));
      expect(
        logger.errorText,
        contains('Still attempting to connect to the device logger'),
      );
    });
  }, overrides: <Type, Generator>{
    Logger: () => logger,
  });

  testUsingContext('Connection error', () async {
    final ForwardingLogReader logReader = await ForwardingLogReader.createLogReader(
      device,
      socketFactory: (String host, int port) => throw Exception('Socket error'),
    );
    await expectLater(
      () => logReader.start(),
      throwsToolExit(message: 'Connection failed:'),
    );
  }, overrides: <Type, Generator>{
    Logger: () => logger,
  });
}

// ignore: avoid_implementing_value_types
class _FakeDevice extends Fake implements Device {
  _FakeDevice();

  @override
  final name = 'Device';

  @override
  final DevicePortForwarder portForwarder = const NoOpDevicePortForwarder();
}

class _FakeSocket extends Fake implements Socket {
  _FakeSocket();

  @override
  InternetAddress get remoteAddress => InternetAddress.loopbackIPv4;

  @override
  int get remotePort => 12345;

  @override
  void destroy() {}
}

class _FakeNoResponseSocket extends _FakeSocket {
  _FakeNoResponseSocket();

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List data)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    const stream = Stream<Uint8List>.empty();
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

class _FakeWorkingSocket extends _FakeSocket {
  _FakeWorkingSocket(String message)
      : this.fromChunks(<List<int>>[utf8.encode('ACCEPTED'), utf8.encode(message)]);

  _FakeWorkingSocket.fromChunks(List<List<int>> chunks)
      : this.fromStream(Stream<Uint8List>.fromIterable(chunks.map(Uint8List.fromList)));

  _FakeWorkingSocket.fromStream(this._stream);

  final Stream<Uint8List> _stream;

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List data)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return _stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}
