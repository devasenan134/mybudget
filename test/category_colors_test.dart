import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/ivy_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('categories get different colors until the palette runs out', () async {
    SharedPreferences.setMockInitialValues({});
    final db = BudgetDb.memory(await SharedPreferences.getInstance());
    // A chosen color stays, even if it is one a default would use.
    db.saveStyle('Pets', 0xff13b886, 'pets');
    final names = [
      'Groceries',
      'Pets',
      'Gym',
      'Travel',
      'Gifts',
      'Kids',
      'Coffee',
      'Books',
      'Games',
      'Health',
    ];
    final styles = CategoryStyles(db, names);
    final colors = [for (final n in names) styles.of(n).color];
    expect(styles.of('Pets').color, const Color(0xff13b886));
    expect(colors.toSet(), hasLength(names.length));
  });
}
