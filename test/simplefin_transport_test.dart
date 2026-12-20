import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mybudget/simplefin.dart';

// Fake demo access link and setup token; not real credentials.
final access = Uri.parse('https://demo:demo@bridge.simplefin.org/simplefin');
final token = base64.encode(
  utf8.encode('https://bridge.simplefin.org/simplefin/claim/demo'),
);
final now = DateTime.utc(2026, 12, 20, 12);
const timedOut =
    'SimpleFin took too long to respond. Try again in a few minutes.';
const unreachable =
    'Couldn’t reach SimpleFin. Check your connection and try again.';

/// Records the original requests (including their abort triggers).
class FakeBridge extends http.BaseClient {
  FakeBridge(this.reply);

  final Future<http.StreamedResponse> Function(int attempt) reply;
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requests.add(request);
    return reply(requests.length);
  }
}

Future<http.StreamedResponse> ok() async => http.StreamedResponse(
  Stream.value(utf8.encode(jsonEncode({'accounts': [], 'errlist': []}))),
  200,
);

Future<http.StreamedResponse> status(int code) async =>
    http.StreamedResponse(const Stream.empty(), code);

Future<http.StreamedResponse> dropped() async =>
    throw http.ClientException('Connection reset by peer');

SimpleFin bridge(
  FakeBridge client, {
  Duration fetch = const Duration(seconds: 5),
}) => SimpleFin(
  client,
  claimTimeout: const Duration(milliseconds: 50),
  fetchTimeout: fetch,
  retryDelay: const Duration(milliseconds: 10),
);

Matcher bridgeError(String message) =>
    isA<BridgeException>().having((e) => e.message, 'message', message);

void main() {
  test('a slow fetch times out once, aborts, and is not retried', () async {
    final client = FakeBridge((_) => Completer<http.StreamedResponse>().future);
    await expectLater(
      bridge(
        client,
        fetch: const Duration(milliseconds: 50),
      ).fetch(access, now),
      throwsA(bridgeError(timedOut)),
    );
    expect(client.requests, hasLength(1));
    var aborted = false;
    await (client.requests.single as http.Abortable).abortTrigger!.then(
      (_) => aborted = true,
    );
    expect(aborted, isTrue);
  });

  test('a stalled response body counts toward the deadline', () async {
    final client = FakeBridge(
      (_) async =>
          http.StreamedResponse(StreamController<List<int>>().stream, 200),
    );
    await expectLater(
      bridge(
        client,
        fetch: const Duration(milliseconds: 50),
      ).fetch(access, now),
      throwsA(bridgeError(timedOut)),
    );
    expect(client.requests, hasLength(1));
  });

  test(
    'one dropped connection is retried with the same read-only GET',
    () async {
      final client = FakeBridge((attempt) => attempt == 1 ? dropped() : ok());
      final result = await bridge(client).fetch(access, now);
      expect(result.accounts, isEmpty);
      expect(client.requests, hasLength(2));
      for (final request in client.requests) {
        expect(request.method, 'GET');
        expect(request.headers['Authorization'], 'Basic ZGVtbzpkZW1v');
        expect(request.followRedirects, isFalse);
      }
    },
  );

  for (final code in [200, 429, 500]) {
    test('a body broken after HTTP $code headers is not retried', () async {
      final client = FakeBridge(
        (_) async => http.StreamedResponse(
          Stream<List<int>>.error(http.ClientException('Connection reset')),
          code,
        ),
      );
      await expectLater(
        bridge(client).fetch(access, now),
        throwsA(bridgeError(unreachable)),
      );
      expect(client.requests, hasLength(1));
    });
  }

  test('repeated transport failures stop after one retry', () async {
    final client = FakeBridge((_) => dropped());
    await expectLater(
      bridge(client).fetch(access, now),
      throwsA(bridgeError(unreachable)),
    );
    expect(client.requests, hasLength(2));
  });

  test('no retry when too little of the deadline remains', () async {
    final client = FakeBridge((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      throw http.ClientException('Network is unreachable');
    });
    await expectLater(
      bridge(
        client,
        fetch: const Duration(milliseconds: 100),
      ).fetch(access, now),
      throwsA(bridgeError(unreachable)),
    );
    expect(client.requests, hasLength(1));
  });

  test('non-transport errors are not retried', () async {
    final client = FakeBridge((_) async => throw Exception('TLS handshake'));
    await expectLater(
      bridge(client).fetch(access, now),
      throwsA(bridgeError(unreachable)),
    );
    expect(client.requests, hasLength(1));
  });

  for (final code in [402, 403, 429, 500, 503]) {
    test('HTTP $code is reported without a retry', () async {
      final client = FakeBridge((_) => status(code));
      await expectLater(
        bridge(client).fetch(access, now),
        throwsA(isA<BridgeException>()),
      );
      expect(client.requests, hasLength(1));
    });
  }

  test('setup-token claim is never retried', () async {
    final dropping = FakeBridge((_) => dropped());
    await expectLater(
      bridge(dropping).claim(token),
      throwsA(bridgeError(unreachable)),
    );
    expect(dropping.requests, hasLength(1));
    expect(dropping.requests.single.method, 'POST');

    final slow = FakeBridge((_) => Completer<http.StreamedResponse>().future);
    await expectLater(
      bridge(slow).claim(token),
      throwsA(bridgeError(timedOut)),
    );
    expect(slow.requests, hasLength(1));
  });

  test('default deadlines give fetch more time than claim', () {
    final client = SimpleFin(FakeBridge((_) => ok()));
    expect(client.fetchTimeout, const Duration(seconds: 90));
    expect(client.claimTimeout, const Duration(seconds: 25));
  });
}
