import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mybudget/bank_data.dart';
import 'package:mybudget/simplefin.dart';
import 'package:mybudget/wallet_models.dart';

const bridge = 'https://bridge.simplefin.org/simplefin';
final now = DateTime.utc(2026, 12, 20, 12);

Map<String, dynamic> record(String id, List<Map<String, dynamic>> entries) => {
  'conn_id': 'example-connection',
  'id': id,
  'name': id,
  'currency': 'CAD',
  'balance': '123.45',
  'transactions': entries,
};

Map<String, dynamic> transaction(
  String id,
  String amount, {
  bool pending = false,
}) => {
  'id': id,
  'posted': pending ? 0 : now.millisecondsSinceEpoch ~/ 1000,
  'amount': amount,
  'description': id,
  'pending': pending,
};

void main() {
  test(
    'claims a Bridge token and fetches using a separate authorization header',
    () async {
      final requests = <http.Request>[];
      final client = SimpleFin(
        MockClient((request) async {
          requests.add(request);
          if (request.method == 'POST') {
            return http.Response(
              bridge.replaceFirst('https://', 'https://demo:secret@'),
              200,
            );
          }
          return http.Response(
            jsonEncode({'accounts': [], 'errlist': []}),
            200,
          );
        }),
      );

      final access = await client.claim(
        base64.encode(utf8.encode('$bridge/claim/example')),
      );
      await client.fetch(access, now);
      expect(requests.first.url.path, '/simplefin/claim/example');
      final fetch = requests.last;
      expect(fetch.url.userInfo, isEmpty);
      expect(fetch.url.path, '/simplefin/accounts');
      expect(fetch.url.queryParameters['version'], '2');
      expect(fetch.url.queryParameters['pending'], '1');
      expect(fetch.headers['Authorization'], 'Basic ZGVtbzpzZWNyZXQ=');
      expect(fetch.followRedirects, isFalse);
      // Wider ranges make SimpleFin return a gen.api notice on every refresh.
      final start = int.parse(fetch.url.queryParameters['start-date']!);
      final end = int.parse(fetch.url.queryParameters['end-date']!);
      expect(end - start, lessThanOrEqualTo(45 * 24 * 60 * 60));
      expect(end, greaterThan(now.millisecondsSinceEpoch ~/ 1000));
    },
  );

  test('rejects setup tokens that point outside SimpleFin Bridge', () async {
    final client = SimpleFin(
      MockClient((_) async {
        fail('Invalid tokens should never reach the network');
      }),
    );
    final token = base64.encode(
      utf8.encode('https://example.org/simplefin/claim/token'),
    );
    await expectLater(client.claim(token), throwsA(isA<BridgeException>()));
  });

  test(
    'merges overlapping imports without losing history or duplicating postings',
    () {
      final existing = [
        record('Chequing', [
          transaction('older', '25.10'),
          transaction('same', '-5.00'),
          transaction('pending', '-2.00', pending: true),
        ]),
        record('Card', [transaction('same', '-20.00')]),
      ];
      final upstream = BridgeImport([
        record('Chequing', [
          transaction('same', '-8.00'),
          transaction('posted', '-2.00'),
        ]),
        record('Card', []),
      ], null);
      final merged = mergeBankAccounts(existing, upstream);
      final again = mergeBankAccounts(merged, upstream);
      final data = readBankData({'accounts': again}, null);

      expect(data.accounts.length, 2);
      expect(data.entries.length, 4);
      expect(data.entries.map((entry) => entry.id).toSet().length, 4);
      expect(data.entries.any((entry) => entry.pending), isFalse);
      expect(
        data.entries.singleWhere((entry) => entry.name == 'older').kind,
        Kind.inflow,
      );
      expect(
        data.entries
            .singleWhere(
              (entry) =>
                  entry.name == 'same' && entry.account.name == 'Chequing',
            )
            .cents,
        800,
      );
    },
  );

  test(
    'preserves previous pending activity if Bridge reports partial data',
    () {
      final existing = [
        record('Chequing', [transaction('pending', '-2.00', pending: true)]),
      ];
      final partial = BridgeImport([record('Chequing', [])], 'Incomplete');
      final data = readBankData({
        'accounts': mergeBankAccounts(existing, partial),
      }, null);
      expect(data.entries.single.pending, isTrue);
    },
  );

  test('a complete import drops accounts Bridge no longer lists', () {
    final existing = [record('Old chequing', []), record('Chequing', [])];
    final merged = mergeBankAccounts(
      existing,
      BridgeImport([record('Chequing', [])], null),
    );
    expect(merged.map((account) => account['id']), ['Chequing']);
  });

  test('keeps a left-out account whose connection Bridge flagged', () {
    final existing = [record('Card', []), record('Chequing', [])];
    final merged = mergeBankAccounts(
      existing,
      BridgeImport(
        [record('Chequing', [])],
        'Incomplete',
        issues: [
          {'code': 'con.auth', 'conn_id': 'example-connection'},
        ],
      ),
    );
    expect(merged.length, 2);
  });

  test('keeps left-out accounts when a problem names no account', () {
    final existing = [record('Card', []), record('Chequing', [])];
    for (final issues in [
      [
        {'code': 'gen.api'},
      ],
      const <Map<String, dynamic>>[],
    ]) {
      final merged = mergeBankAccounts(
        existing,
        BridgeImport([record('Chequing', [])], 'Incomplete', issues: issues),
      );
      expect(merged.length, 2);
    }
  });

  test('drops a stale account even when other accounts are missing data', () {
    final existing = [
      record('Old chequing', []),
      record('Chequing', []),
      record('Card', []),
    ];
    final merged = mergeBankAccounts(
      existing,
      BridgeImport(
        [record('Chequing', []), record('Card', [])],
        'Some transactions are missing',
        issues: [
          {
            'code': 'act.missingdata',
            'conn_id': 'example-connection',
            'account_id': 'Card',
          },
        ],
      ),
    );
    expect(merged.map((account) => account['id']), ['Chequing', 'Card']);
  });
}
