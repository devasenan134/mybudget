import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/bank_alerts.dart';
import 'package:mybudget/wallet_models.dart';

const account = Account('Visa', 'CAD', 0, Icons.credit_card, manualId: 'v');
final noon = DateTime(2026, 12, 10, 12);

BankAlert alert({
  DateTime? at,
  String source = 'bank',
  String name = 'Juniper Coffee',
  bool posted = false,
  String? movement,
}) => BankAlert(
  id: 'x',
  source: source,
  time: at ?? noon,
  amount: '4.50',
  description: name,
  kind: Kind.expense,
  posted: posted,
  movement: movement,
);

/// Whether [next] may repeat a transaction saved from [first], or typed in
/// at noon when [first] is null.
bool repeats(BankAlert? first, BankAlert next, {Kind kind = Kind.expense}) =>
    mayRepeat(
      next,
      next.time,
      Entry('1', account, first?.time ?? noon, 'Coffee', 450, kind),
      first?.receipt,
    );

void main() {
  final tomorrow = noon.add(const Duration(days: 1));

  test('two purchase alerts from one source are two purchases', () {
    expect(repeats(alert(), alert(at: tomorrow)), isFalse);
    expect(
      repeats(alert(), alert(at: noon.add(const Duration(hours: 2)))),
      isFalse,
    );
    expect(
      repeats(alert(), alert(at: noon.add(const Duration(minutes: 5)))),
      isTrue,
    );
  });

  test('a posting alert may repeat its purchase alert', () {
    expect(repeats(alert(), alert(at: tomorrow, posted: true)), isTrue);
    expect(
      repeats(alert(posted: true), alert(at: tomorrow, posted: true)),
      isFalse,
    );
    expect(
      repeats(alert(), alert(at: tomorrow, posted: true, name: 'City Books')),
      isFalse,
    );
    // Without a merchant there is nothing to tell them apart by.
    expect(
      repeats(
        alert(),
        alert(at: tomorrow, posted: true, name: 'Card purchase'),
      ),
      isTrue,
    );
  });

  test('two sources may report one purchase', () {
    final wallet = alert(source: 'wallet', name: 'Juniper');
    expect(repeats(alert(), wallet), isTrue);
    expect(repeats(alert(), alert(source: 'wallet', at: tomorrow)), isFalse);
    expect(
      repeats(alert(), alert(source: 'sms', at: tomorrow, posted: true)),
      isTrue,
    );
  });

  test('typed entries and transfers keep the seven days', () {
    final later = noon.add(const Duration(days: 3));
    expect(repeats(null, alert(at: later)), isTrue);
    expect(repeats(alert(), alert(at: later, movement: 'own')), isTrue);
    expect(repeats(alert(), alert(at: later), kind: Kind.transfer), isTrue);
    expect(
      repeats(null, alert(at: noon.add(const Duration(days: 8)))),
      isFalse,
    );
  });
}
