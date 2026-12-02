import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

class _OnlyReaderClient implements HttpClient {
  _OnlyReaderClient(this.real);
  final HttpClient real;
  @override
  set connectionTimeout(Duration? value) => real.connectionTimeout = value;
  @override
  Duration? get connectionTimeout => real.connectionTimeout;
  @override
  Future<HttpClientRequest> getUrl(Uri uri) {
    if (uri.toString() == creditIndexUrl)
      throw const SocketException('Controlled failure of direct path');
    return real.getUrl(uri);
  }

  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OnlyReader extends HttpOverrides {
  _OnlyReader(this.real);
  final HttpClient real;
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _OnlyReaderClient(real);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('LIVE production fetch verifies direct BCV and reader fallback', () async {
    final previous = HttpOverrides.current;
    HttpOverrides.global = null;
    final real = HttpClient();
    try {
      String? directTransport, readerTransport;
      final direct = await fetchCreditIndex(
        onTransport: (value) => directTransport = value,
      );
      HttpOverrides.global = _OnlyReader(real);
      final fallback = await fetchCreditIndex(
        onTransport: (value) => readerTransport = value,
      );
      final now = creditIndexDay(DateTime.now());
      final a = creditIndexForDate(direct, now)!;
      final b = creditIndexForDate(fallback, now)!;
      expect(b['date'], a['date']);
      expect(b['index'], a['index']);
      expect(readerTransport, 'reader');
      print(
        'LIVE Flutter primary=$directTransport fallback=$readerTransport date=${b['date']} index=${b['index']} quotes=${fallback.length}',
      );
    } finally {
      real.close(force: true);
      HttpOverrides.global = previous;
    }
  });
}
