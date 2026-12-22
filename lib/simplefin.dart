import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

const bridgeSetupUrl = 'https://bridge.simplefin.org/simplefin/create';

class BridgeException implements Exception {
  const BridgeException(this.message);
  final String message;
}

class BridgeImport {
  const BridgeImport(this.accounts, this.warning, {this.issues = const []});
  final List<Map<String, dynamic>> accounts;
  final String? warning;

  /// Raw `errlist` entries; only codes and IDs are read, never shown.
  final List<dynamic> issues;
}

const _timedOut =
    'SimpleFin took too long to respond. Try again in a few minutes.';
const _unreachable =
    'Couldn’t reach SimpleFin. Check your connection and try again.';

class SimpleFin {
  SimpleFin(
    this.client, {
    this.claimTimeout = const Duration(seconds: 25),
    this.fetchTimeout = const Duration(seconds: 90),
    this.retryDelay = const Duration(seconds: 2),
  });

  final http.Client client;

  /// Deadline for the one-time setup-token claim.
  final Duration claimTimeout;

  /// Overall deadline for an account fetch, including any retry. Bridge
  /// gathers data from institutions during the request, so it can be slow.
  final Duration fetchTimeout;

  /// Pause before the single retry of a read-only fetch.
  final Duration retryDelay;
  static const _hosts = {'bridge.simplefin.org', 'beta-bridge.simplefin.org'};

  Uri _bridgeUrl(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        !_hosts.contains(uri.host) ||
        uri.port != 443 ||
        uri.hasFragment ||
        uri.hasQuery ||
        uri.pathSegments.isEmpty ||
        uri.pathSegments.first != 'simplefin' ||
        uri.pathSegments.any((part) => part == '.' || part == '..')) {
      throw const BridgeException('This is not a valid SimpleFin Bridge link.');
    }
    return uri;
  }

  Future<Uri> claim(String token) async {
    final String decoded;
    try {
      decoded = utf8.decode(base64.decode(token.replaceAll(RegExp(r'\s'), '')));
    } on FormatException {
      throw const BridgeException('Paste a valid SimpleFin setup token.');
    }
    final url = _bridgeUrl(decoded);
    if (url.userInfo.isNotEmpty ||
        url.pathSegments.length != 3 ||
        url.pathSegments[1] != 'claim' ||
        url.pathSegments[2].isEmpty) {
      throw const BridgeException('Paste a valid SimpleFin setup token.');
    }
    // Never retried: a claim can succeed even when the reply is lost.
    final response = await _send(
      (abort) => http.AbortableRequest('POST', url, abortTrigger: abort),
      claimTimeout,
    );
    if (response.statusCode == 403 || response.statusCode == 404) {
      throw const BridgeException(
        'This setup token could not be claimed. Revoke it in SimpleFin if it may have been used by someone else, then generate a new token.',
      );
    }
    _checkStatus(response);
    final access = _bridgeUrl(response.body.trim());
    _credentials(access);
    return access;
  }

  Future<BridgeImport> fetch(Uri access, DateTime now) async {
    final uri = _bridgeUrl(access.toString());
    final credentials = _credentials(uri);
    final end = now.millisecondsSinceEpoch ~/ 1000 + 1;
    // SimpleFin flags any wider range with a gen.api notice.
    final start = end - _fetchWindow.inSeconds;
    final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    final endpoint = uri.replace(
      userInfo: '',
      path: '${path}accounts',
      queryParameters: {
        'version': '2',
        'start-date': '$start',
        'end-date': '$end',
        'pending': '1',
      },
    );
    final authorization = 'Basic ${base64.encode(utf8.encode(credentials))}';
    final response = await _send(
      (abort) =>
          http.AbortableRequest('GET', endpoint, abortTrigger: abort)
            ..headers['Authorization'] = authorization,
      fetchTimeout,
      retryTransport: true,
    );
    _checkStatus(response);
    try {
      final payload =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final issues = (payload['errlist'] as List?) ?? const [];
      final legacyIssues = (payload['errors'] as List?) ?? const [];
      final accounts = (payload['accounts'] as List)
          .cast<Map<String, dynamic>>();
      final warning = describeBridgeIssues(issues, legacyIssues);
      return BridgeImport(accounts, warning, issues: issues);
    } on FormatException {
      throw const BridgeException('SimpleFin returned an unreadable response.');
    } on TypeError {
      throw const BridgeException('SimpleFin returned an unreadable response.');
    }
  }

  String _credentials(Uri uri) {
    final fields = uri.userInfo.split(':');
    if (fields.length != 2 || fields.any((part) => part.isEmpty)) {
      throw const BridgeException(
        'SimpleFin did not provide a valid access link.',
      );
    }
    return fields.map(Uri.decodeComponent).join(':');
  }

  /// Sends a request built by [build] within [deadline].
  ///
  /// A timeout aborts the request and is never retried. With
  /// [retryTransport], one connection-level failure (no HTTP status) is
  /// retried if time remains, only when no response headers arrived. HTTP
  /// statuses, including 429, and broken response bodies are never retried.
  Future<http.Response> _send(
    http.BaseRequest Function(Future<void> abort) build,
    Duration deadline, {
    bool retryTransport = false,
  }) async {
    final clock = Stopwatch()..start();
    for (var attempt = 0; ; attempt++) {
      final abort = Completer<void>();
      final request = build(abort.future)..followRedirects = false;
      // Once headers arrive Bridge has answered (maybe with 429); a broken
      // body after that is not a connection failure and is not retried.
      var answered = false;
      try {
        return await client
            .send(request)
            .then((response) {
              answered = true;
              return http.Response.fromStream(response);
            })
            .timeout(deadline - clock.elapsed);
      } on TimeoutException {
        abort.complete();
        throw const BridgeException(_timedOut);
      } on http.ClientException {
        // IOClient wraps socket and HTTP-protocol failures in ClientException.
        final remaining = deadline - clock.elapsed - retryDelay;
        if (!retryTransport ||
            answered ||
            attempt > 0 ||
            remaining < deadline ~/ 4) {
          throw const BridgeException(_unreachable);
        }
        await Future<void>.delayed(retryDelay);
      } on Exception {
        throw const BridgeException(_unreachable);
      }
    }
  }

  void _checkStatus(http.Response response) {
    switch (response.statusCode) {
      case 200:
        return;
      case 402:
        throw const BridgeException(
          'Check your SimpleFin Bridge subscription.',
        );
      case 403:
        throw const BridgeException(
          'SimpleFin access was denied. Check the connection or use a new setup token.',
        );
      case 429:
        throw const BridgeException(
          'SimpleFin has limited requests. Try again later.',
        );
      default:
        throw const BridgeException(
          'SimpleFin could not complete the request. Try again later.',
        );
    }
  }
}

/// Longest history SimpleFin recommends per request. Older imported entries
/// are kept when refreshes merge.
const _fetchWindow = Duration(days: 45);

const _fallbackIssue =
    'SimpleFin reported incomplete data. Check your connections in SimpleFin Bridge.';

/// Turns SimpleFin `errlist` codes into app-written guidance.
/// Never shows `msg` or legacy `errors` text: they can name institutions or
/// echo server details. Unknown subcodes fall back to their prefix, as the
/// protocol asks; unknown prefixes and legacy errors get [_fallbackIssue].
String? describeBridgeIssues(List<dynamic> errlist, List<dynamic> legacy) {
  // Distinct connection/account IDs per code; issues without an ID count once each.
  final ids = <String, List<Object?>>{};
  for (final issue in errlist) {
    final code = issue is Map && issue['code'] is String
        ? issue['code'] as String
        : '';
    final key = switch (code) {
      'gen.auth' || 'gen.api' || 'con.auth' => code,
      'act.failed' || 'act.missingdata' => code,
      _ when code.startsWith('con.') => 'con.',
      _ when code.startsWith('act.') => 'act.',
      _ => 'other',
    };
    // Account issues key on (connection, account) so several accounts at one
    // institution count separately. IDs are only counted, never shown.
    final id = issue is! Map
        ? null
        : key.startsWith('act.')
        ? (issue['account_id'] == null
              ? null
              : (issue['conn_id'], issue['account_id']))
        : issue['conn_id'];
    (ids[key] ??= []).add(id);
  }
  int count(String key) =>
      ids[key]!.nonNulls.toSet().length +
      ids[key]!.where((id) => id == null).length;
  String accounts(String key) =>
      count(key) == 1 ? '1 account' : '${count(key)} accounts';

  String connections(String key) {
    final n = count(key);
    return n == 1 ? 'A bank connection needs' : '$n bank connections need';
  }

  final lines = [
    if (ids.containsKey('gen.auth')) 'SimpleFin couldn’t verify this app’s access. Use Replace token with a new setup token.',
    if (ids.containsKey('con.auth'))
      '${connections('con.auth')} you to sign in again in SimpleFin Bridge.',
    if (ids.containsKey('con.'))
      '${connections('con.')} attention in SimpleFin Bridge.',
    if (ids.containsKey('act.missingdata'))
      'Some transactions are missing for ${accounts('act.missingdata')}. Try refreshing later.',
    if (ids.containsKey('act.failed'))
      'SimpleFin couldn’t update ${accounts('act.failed')}. Try refreshing later.',
    if (ids.containsKey('act.'))
      'SimpleFin reported a problem with ${accounts('act.')}. Try refreshing later.',
    if (ids.containsKey('gen.api') ||
        ids.containsKey('other') ||
        (ids.isEmpty && legacy.isNotEmpty))
      _fallbackIssue,
  ];
  return lines.isEmpty ? null : lines.join(' ');
}

String bankAccountId(Map<String, dynamic> account) =>
    jsonEncode([account['conn_id'] as String? ?? '', account['id'] as String]);

String bankEntryId(String accountId, String transactionId) =>
    jsonEncode([accountId, transactionId]);

/// Overlapping imports update known transaction IDs and retain older history.
/// Saved accounts Bridge no longer lists are dropped (a re-linked bank or
/// replaced token gets new IDs), unless Bridge flagged their connection or
/// account, or reported a problem it did not tie to one.
List<Map<String, dynamic>> mergeBankAccounts(
  List<Map<String, dynamic>> existing,
  BridgeImport incoming,
) {
  final listed = incoming.accounts.map(bankAccountId).toSet();
  final issues = [
    for (final issue in incoming.issues)
      if (issue is Map) issue else const <String, dynamic>{},
  ];
  String code(Map issue) => issue['code'] is String ? issue['code'] : '';
  final keepAll =
      (incoming.warning != null && issues.isEmpty) ||
      issues.any(
        (i) => !code(i).startsWith('con.') && !code(i).startsWith('act.'),
      );
  final flaggedConnections = {
    for (final i in issues)
      if (code(i).startsWith('con.')) i['conn_id'],
  };
  final flaggedAccounts = {
    for (final i in issues)
      if (code(i).startsWith('act.')) (i['conn_id'], i['account_id']),
  };
  bool keep(Map<String, dynamic> account) =>
      keepAll ||
      listed.contains(bankAccountId(account)) ||
      flaggedConnections.contains(account['conn_id']) ||
      flaggedAccounts.contains((account['conn_id'], account['id']));
  final byAccount = {
    for (final account in existing)
      if (keep(account)) bankAccountId(account): account,
  };
  for (final account in incoming.accounts) {
    final id = bankAccountId(account);
    final previous = byAccount[id];
    final transactions = account['transactions'] as List?;
    final byEntry = <String, Map<String, dynamic>>{};
    for (final raw in (previous?['transactions'] as List?) ?? const []) {
      final entry = raw as Map<String, dynamic>;
      if (transactions == null ||
          incoming.warning != null ||
          !_pending(entry)) {
        byEntry[entry['id'] as String] = entry;
      }
    }
    for (final raw in transactions ?? const []) {
      final entry = raw as Map<String, dynamic>;
      byEntry[entry['id'] as String] = entry;
    }
    byAccount[id] = {...account, 'transactions': byEntry.values.toList()};
  }
  return byAccount.values.toList();
}

bool _pending(Map<String, dynamic> entry) =>
    entry['pending'] == true || entry['posted'] == 0;
