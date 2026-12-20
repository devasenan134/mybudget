import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/simplefin.dart';

// Fake payload text standing in for anything SimpleFin might echo.
const secret = 'Jim Example Bank https://user:pass@bridge.simplefin.org';

Map<String, String> issue(String code, {String? conn, String? account}) => {
  'code': code,
  'msg': secret,
  'conn_id': ?conn,
  'account_id': ?account,
};

void main() {
  test('no issues means no warning', () {
    expect(describeBridgeIssues(const [], const []), isNull);
  });

  test('known codes map to actionable app text', () {
    expect(
      describeBridgeIssues([issue('gen.auth')], const []),
      'SimpleFin couldn’t verify this app’s access. Use Replace token with a new setup token.',
    );
    expect(
      describeBridgeIssues([
        issue('con.auth', conn: 'C1'),
        issue('con.auth', conn: 'C2'),
        issue('con.auth', conn: 'C2'),
      ], const []),
      '2 bank connections need you to sign in again in SimpleFin Bridge.',
    );
    expect(
      describeBridgeIssues([issue('act.failed', account: 'A1')], const []),
      'SimpleFin couldn’t update 1 account. Try refreshing later.',
    );
  });

  test('accounts at one connection are counted separately', () {
    expect(
      describeBridgeIssues([
        issue('act.missingdata', conn: 'C1', account: 'A1'),
        issue('act.missingdata', conn: 'C1', account: 'A2'),
        issue('act.missingdata', conn: 'C1', account: 'A2'),
        issue('act.missingdata', conn: 'C2', account: 'A1'),
      ], const []),
      'Some transactions are missing for 3 accounts. Try refreshing later.',
    );
  });

  test('unknown subcodes fall back to their prefix', () {
    expect(
      describeBridgeIssues([issue('con.mfa', conn: 'C1')], const []),
      'A bank connection needs attention in SimpleFin Bridge.',
    );
    expect(
      describeBridgeIssues([issue('act.closed', account: 'A1')], const []),
      'SimpleFin reported a problem with 1 account. Try refreshing later.',
    );
  });

  test('unknown, malformed and legacy issues use the safe fallback', () {
    const fallback =
        'SimpleFin reported incomplete data. Check your connections in SimpleFin Bridge.';
    expect(describeBridgeIssues(const [], const [secret]), fallback);
    expect(describeBridgeIssues([issue('xyz.boom')], const []), fallback);
    expect(describeBridgeIssues(const ['not a map', 7], const []), fallback);
    expect(describeBridgeIssues([issue('gen.api')], const []), fallback);
  });

  test('payload text and IDs never reach the UI string', () {
    final text = describeBridgeIssues(
      [
        issue('gen.auth'),
        issue('con.auth', conn: 'CON-secret'),
        issue('act.failed', conn: 'CON-secret', account: 'ACT-secret'),
        issue('mystery'),
      ],
      const [secret],
    )!;
    expect(text, isNot(contains('Jim')));
    expect(text, isNot(contains('pass')));
    expect(text, isNot(contains('secret')));
  });
}
