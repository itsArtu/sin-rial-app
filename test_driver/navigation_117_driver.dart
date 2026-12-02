import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  const adb =
      r'C:\Users\Arturo\AppData\Local\Android\Sdk\platform-tools\adb.exe';
  const serial = 'emulator-5580';
  final check = await Process.run(adb, [
    '-s',
    serial,
    'shell',
    'getprop',
    'ro.kernel.qemu',
  ]);
  if (check.exitCode != 0 || check.stdout.toString().trim() != '1') {
    throw StateError(
      'The benchmark requires emulator-5580; refusing device interaction.',
    );
  }
  final driver = await FlutterDriver.connect() as VMServiceFlutterDriver;
  final service = driver.serviceClient;
  await service.streamListen('Extension');
  final directory = Directory('build/performance117')
    ..createSync(recursive: true);
  service.onExtensionEvent.listen((event) async {
    if (event.extensionKind != 'benchmark117.action') return;
    final action = event.extensionData!.data;
    final name = action['name'].toString();
    var error = '';
    try {
      final window = await Process.run(adb, [
        '-s',
        serial,
        'shell',
        'dumpsys',
        'window',
      ]);
      final focus = window.stdout
          .toString()
          .split('\n')
          .where((line) => line.contains('mCurrentFocus'))
          .join();
      if (!focus.contains('com.lacaprichosa.benchmark/')) {
        throw StateError(
          'Benchmark does not own the focused window; refusing $name.',
        );
      }
      if (action['action'] == 'input') {
        final text = action['text'].toString();
        if (text != 'Descripcion de prueba') {
          throw StateError('Unexpected synthetic input.');
        }
        final result = await Process.run(adb, [
          '-s',
          serial,
          'shell',
          'input',
          'text',
          text.replaceAll(' ', '%s'),
        ]);
        if (result.exitCode != 0) {
          throw StateError('Native input failed: ${result.stderr}');
        }
      } else if (action['action'] == 'screenshot') {
        if (!RegExp(r'^117-[a-z-]+$').hasMatch(name)) {
          throw StateError('Invalid screenshot name.');
        }
        final result = await Process.run(adb, [
          '-s',
          serial,
          'exec-out',
          'screencap',
          '-p',
        ], stdoutEncoding: null);
        if (result.exitCode != 0) {
          throw StateError('Native screenshot failed: ${result.stderr}');
        }
        final bytes = result.stdout as List<int>;
        if (bytes.length < 1000 || bytes[0] != 137 || bytes[1] != 80) {
          throw StateError('Invalid PNG.');
        }
        await File('${directory.path}/$name.png').writeAsBytes(bytes);
      } else {
        throw StateError('Unknown host action.');
      }
      stdout.writeln('BENCHMARK117_ACK $name');
    } catch (failure) {
      error = failure.toString();
    }
    await service.callServiceExtension(
      'ext.benchmark117.ack',
      isolateId: driver.appIsolate.id,
      args: {'name': name, 'error': error},
    );
  });
  await integrationDriver(
    driver: driver,
    writeResponseOnFailure: true,
    responseDataCallback: (data) => writeResponseData(
      data,
      destinationDirectory: directory.path,
      testOutputFilename: 'results',
    ),
  );
}
