part of 'main.dart';

const creditIndexUrl =
    'https://www.bcv.org.ve/estadisticas/indice-de-inversion';
// The reader retrieves this fixed public BCV page as HTML; no account data is
// sent. It provides a different network route when mobile access to BCV fails.
const creditIndexReaderUrl = 'https://r.jina.ai/$creditIndexUrl';

String creditIndexFailureCode(Object error) => switch (error) {
  TimeoutException() => 'timeout',
  TlsException() => 'tls',
  SocketException() => 'connection',
  HttpException() => 'http',
  FormatException() => 'format',
  _ => 'unknown',
};

class CreditIndexFetchException implements Exception {
  const CreditIndexFetchException(this.failures);
  final List<String> failures;
  @override
  String toString() => 'UVC: ${failures.join(',')}';
}

// Publication dates are Venezuelan calendar days, regardless of device zone.
DateTime creditIndexDay(DateTime instant) {
  final date = caracasTime(instant);
  return DateTime(date.year, date.month, date.day);
}

DateTime? _creditQuoteDate(Object? raw) {
  final text = raw?.toString() ?? '';
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}(?:T|$)').hasMatch(text)) return null;
  final day = DateTime.tryParse(text.substring(0, 10));
  return day != null && isoDate(day) == text.substring(0, 10) ? day : null;
}

List<Map<String, dynamic>> mergeCreditIndexQuotes(Iterable<dynamic> values) {
  final byDate = <String, Map<String, dynamic>>{};
  for (final raw in values.whereType<Map>()) {
    final date = _creditQuoteDate(raw['date']);
    final value = Decimal.tryParse(raw['index']?.toString() ?? '');
    if (date == null ||
        value == null ||
        value <= Decimal.zero ||
        value.toDouble() > 1000000000)
      continue;
    final key = date.toIso8601String();
    byDate[key] = {'date': key, 'index': value.toString()};
  }
  return byDate.values.toList()
    ..sort((a, b) => a['date'].toString().compareTo(b['date'].toString()));
}

// The BCV table also contains exchange rates and the obsolete index. Match the
// current-expression column explicitly so neither can become an IDI by mistake.
List<Map<String, dynamic>> parseCreditIndexTable(String source) {
  final document = html_parser.parse(source);
  final quotes = <Map<String, dynamic>>[];
  for (final row in document.querySelectorAll('.view-id-nuevo_indicador tr')) {
    final dateCell = row.querySelector(
      '.views-field-field-fecha-del-indicador',
    );
    final valueCell = row.querySelector('td.views-field-nothing');
    if (dateCell == null || valueCell == null) continue;
    final parts = dateCell.text.trim().split('-');
    if (parts.length != 3) continue;
    final day = int.tryParse(parts[0]), month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null) continue;
    final date = DateTime(year, month, day);
    if (date.day != day || date.month != month || date.year != year) continue;
    final text = valueCell.text.trim().replaceAll('.', '').replaceAll(',', '.');
    final value = Decimal.tryParse(text);
    if (value == null || value <= Decimal.zero || value.toDouble() > 1000000000)
      continue;
    quotes.add({'date': date.toIso8601String(), 'index': value.toString()});
  }
  if (quotes.isEmpty)
    throw const FormatException('El BCV no devolvió un IDI válido.');
  return mergeCreditIndexQuotes(quotes);
}

Map<String, dynamic>? creditIndexForDate(
  Iterable<dynamic> quotes,
  DateTime date,
) {
  final day = DateTime(date.year, date.month, date.day);
  Map<String, dynamic>? latest;
  DateTime? latestDate;
  for (final raw in quotes.whereType<Map>()) {
    final quoteDate = _creditQuoteDate(raw['date']);
    final value = numberValue(raw['index']);
    if (quoteDate == null ||
        quoteDate.isAfter(day) ||
        !value.isFinite ||
        value <= 0 ||
        value > 1000000000)
      continue;
    if (latestDate == null || !quoteDate.isBefore(latestDate)) {
      latest = Map<String, dynamic>.from(raw);
      latestDate = quoteDate;
    }
  }
  return latest;
}

Future<List<Map<String, dynamic>>> _fetchCreditIndexFrom(
  String endpoint,
  bool reader,
) async {
  final timeout = Duration(seconds: reader ? 14 : 8);
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    // One total deadline also bounds DNS, TLS, headers, body and parsing.
    return await (() async {
      final request = await client.getUrl(Uri.parse(endpoint));
      request.headers.set(HttpHeaders.userAgentHeader, 'SinRial/3.7');
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      request.headers.set(HttpHeaders.acceptHeader, 'text/html');
      if (reader) {
        request.headers.set('X-Respond-With', 'html');
        request.headers.set('X-No-Cache', 'true');
      }
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok)
        throw HttpException('IDI HTTP ${response.statusCode}');
      if (response.contentLength > 2 * 1024 * 1024)
        throw const FormatException('Respuesta del BCV demasiado grande.');
      var size = 0;
      final body = await utf8.decoder
          .bind(
            response.map((chunk) {
              size += chunk.length;
              if (size > 2 * 1024 * 1024)
                throw const FormatException(
                  'Respuesta del BCV demasiado grande.',
                );
              return chunk;
            }),
          )
          .join();
      final quotes = await compute(parseCreditIndexTable, body);
      if (creditIndexForDate(quotes, creditIndexDay(DateTime.now())) == null)
        throw const FormatException('El BCV no publicó un IDI vigente.');
      return quotes;
    })().timeout(timeout);
  } finally {
    client.close(force: true);
  }
}

Future<List<Map<String, dynamic>>> fetchCreditIndex({
  void Function(String transport)? onTransport,
}) async {
  final failures = <String>[];
  for (final source in [
    (creditIndexUrl, 'direct'),
    (creditIndexReaderUrl, 'reader'),
  ]) {
    try {
      final quotes = await _fetchCreditIndexFrom(
        source.$1,
        source.$2 == 'reader',
      );
      onTransport?.call(source.$2);
      return quotes;
    } catch (error) {
      failures.add('${source.$2}:${creditIndexFailureCode(error)}');
    }
  }
  throw CreditIndexFetchException(failures);
}

bool applyOfficialCreditIndex(
  Map<String, dynamic> card,
  List<Map<String, dynamic>> quotes,
  DateTime now,
) {
  if (!isIndexedCredit(card)) return false;
  final quote = creditIndexForDate(quotes, now);
  if (quote == null) return false;
  final oldDate = _creditQuoteDate(card['creditIndexDate']);
  if (oldDate != null && oldDate.isAfter(_creditQuoteDate(quote['date'])!))
    return false;
  final oldIndex = numberValue(card['creditIndex']);
  if ((!oldIndex.isFinite || oldIndex <= 0) &&
      Decimal.tryParse(card['creditUnits']?.toString() ?? '') == null)
    return false;
  final before = jsonEncode(card);
  // Migrate existing nominal snapshots once, before replacing their index.
  final units = indexedCreditUnits(card).toString();
  final history = mergeCreditIndexQuotes([
    ...((card['creditIndexHistory'] as List?) ?? []),
    // Imported caches can contain malformed rows. Apply the same validation as
    // quote selection before retaining history, so one bad row cannot prevent
    // every indexed card from refreshing at startup or after unlocking.
    for (final item in quotes.where(
      (q) => creditIndexForDate([q], now) != null,
    ))
      item,
  ]);
  card.addAll({
    'creditUnits': units,
    'creditIndex': quote['index'],
    'creditIndexDate': quote['date'],
    'creditIndexHistory': history,
    'creditIndexSource': 'BCV',
  });
  refreshIndexedCreditBalance(card);
  return jsonEncode(card) != before;
}

bool shouldFetchCreditIndex({
  required DateTime now,
  required Iterable<dynamic> quotes,
  DateTime? checkedAt,
  DateTime? lastAttempt,
  bool force = false,
}) {
  if (force) return true;
  final day = creditIndexDay(now);
  final quote = creditIndexForDate(quotes, day);
  if (checkedAt != null &&
      isSameDate(creditIndexDay(checkedAt), day) &&
      quote != null &&
      isSameDate(DateTime.parse(quote['date']), day)) {
    return false;
  }
  return lastAttempt == null ||
      now.difference(lastAttempt).isNegative ||
      now.difference(lastAttempt) >= const Duration(minutes: 5);
}

extension _CreditIndexActions on _RialAppState {
  Map<String, dynamic>? get officialCreditIndex => creditIndexForDate(
    (state['creditIndexQuotes'] as List?) ?? [],
    creditIndexDay(DateTime.now()),
  );

  bool get creditIndexLoading => _creditIndexPending != null;
  String get creditIndexStatus =>
      state['creditIndexFetchStatus']?.toString() ?? 'unknown';
  String get creditIndexErrorLabel {
    final code = state['creditIndexError']?.toString() ?? '';
    if (code.contains('tls')) return 'No se pudo verificar la conexión segura.';
    if (code.contains('timeout'))
      return 'La consulta tardó demasiado. Reintenta.';
    if (code.contains('connection'))
      return 'No se pudo conectar para consultar el UVC.';
    if (code.contains('http') || code.contains('format'))
      return 'La fuente no respondió con un valor válido.';
    return 'No se pudo consultar el UVC. Reintenta.';
  }

  Future<void> refreshCreditIndex({
    bool force = false,
    bool forEditor = false,
  }) {
    if (!mounted || _restoringBackup) return Future.value();
    // A wallet/editor opened during the initial cache read must promote that
    // request, even when startup had no indexed cards and would skip the fetch.
    _creditIndexForce = _creditIndexForce || force;
    _creditIndexForEditor = _creditIndexForEditor || forEditor;
    if (_creditIndexPending != null) return _creditIndexPending!;
    final originalState = state;
    final completer = Completer<void>();
    _creditIndexPending = completer.future;
    bool canApply() =>
        mounted && !_restoringBackup && identical(state, originalState);
    unawaited(() async {
      try {
        await Future<void>.value();
        if (!canApply()) return;
        _setViewState(() => revision.value++);
        // Background workers update only official quotes, never accounts. Read
        // their independent cache even when the UI revision did not change.
        try {
          final raw = await _storeChannel
              .invokeMethod<String>('readRateState')
              .timeout(const Duration(seconds: 2));
          if (!canApply()) return;
          final saved = raw == null ? null : jsonDecode(raw);
          if (saved is Map &&
              numberValue(saved['creditIndexLastAttemptMillis']) >
                  numberValue(state['creditIndexLastAttemptMillis'])) {
            state['creditIndexQuotes'] = mergeCreditIndexQuotes([
              ...((state['creditIndexQuotes'] as List?) ?? []),
              ...((saved['creditIndexQuotes'] as List?) ?? []),
            ]);
            for (final key in [
              'creditIndexCheckedAt',
              'creditIndexLastAttemptMillis',
              'creditIndexFetchStatus',
              'creditIndexTransport',
              'creditIndexError',
            ]) {
              if (saved.containsKey(key)) state[key] = saved[key];
            }
          }
        } catch (_) {
          /* The foreground fetch still works without native state. */
        }
        if (!canApply()) return;
        final now = DateTime.now();
        final day = creditIndexDay(now);
        final cachedQuotes = mergeCreditIndexQuotes(
          (state['creditIndexQuotes'] as List?) ?? [],
        );
        var changed = false;
        for (final card in maps('accounts')) {
          changed =
              applyOfficialCreditIndex(card, cachedQuotes, day) || changed;
        }
        if (changed) mutate(() {});
        final checked = DateTime.tryParse(
          state['creditIndexCheckedAt']?.toString() ?? '',
        );
        final attemptMillis = numberValue(state['creditIndexLastAttemptMillis'])
            .round();
        final attempt = attemptMillis > 0
            ? DateTime.fromMillisecondsSinceEpoch(attemptMillis)
            : _creditIndexAttempt;
        if (!shouldFetchCreditIndex(
          now: now,
          quotes: cachedQuotes,
          checkedAt: checked,
          lastAttempt: attempt,
          force: _creditIndexForce,
        ))
          return;
        if (!_creditIndexForce &&
            !_creditIndexForEditor &&
            cachedQuotes.isEmpty &&
            !maps('accounts').any(isIndexedCredit))
          return;
        _creditIndexAttempt = now;
        state['creditIndexLastAttemptMillis'] = now.millisecondsSinceEpoch;
        var transport = 'direct';
        final quotes = await fetchCreditIndex(
          onTransport: (value) => transport = value,
        );
        if (!canApply()) return;
        final receivedAt = DateTime.now();
        if (creditIndexForDate(quotes, creditIndexDay(receivedAt)) == null)
          throw const FormatException('El BCV no publicó un IDI vigente.');
        mutate(() {
          final merged = mergeCreditIndexQuotes([...cachedQuotes, ...quotes]);
          state['creditIndexQuotes'] = merged;
          state['creditIndexCheckedAt'] = receivedAt.toUtc().toIso8601String();
          state['creditIndexFetchStatus'] = 'ok';
          state['creditIndexTransport'] = transport;
          state['creditIndexError'] = '';
          for (final card in maps('accounts')) {
            applyOfficialCreditIndex(card, merged, creditIndexDay(receivedAt));
          }
        });
      } catch (error) {
        // Offline: retain the last published quote, its date and the UVC ledger.
        if (canApply())
          mutate(() {
            state['creditIndexFetchStatus'] = 'error';
            state['creditIndexError'] = error is CreditIndexFetchException
                ? error.failures.join(',')
                : creditIndexFailureCode(error);
          });
      } finally {
        _creditIndexForce = false;
        _creditIndexForEditor = false;
        _creditIndexPending = null;
        if (mounted) _setViewState(() => revision.value++);
        completer.complete();
      }
    }());
    return completer.future;
  }
}
