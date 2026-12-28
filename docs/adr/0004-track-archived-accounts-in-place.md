# Track archived accounts in place

Leaving bank sync ([ADR 0003](0003-read-bank-alerts-instead-of-syncing.md)) left imported accounts frozen at their last balance. In 1.3.0 the user had to create a second account to continue one, which split its history. From 1.4.0 an archived account becomes tracked under its existing key: imported transactions keep the bank's record, new ones are saved beside them, and the balance starts from an opening adjustment. Edits, tags, transfer links and planned payments keep working because they all refer to that key.

## Consequences

- The user can edit or delete an imported transaction. Their change is saved beside the bank's record, which stays as it was. It never changes that account's balance, which already came from the bank. A linked transfer on a tracked account follows the change. The same goes for marking a pending one as posted.
- The tracked balance counts only the opening adjustment and later transactions. The imported transactions are already part of the opening balance, so adding them would count them twice.
- From 1.4.2, saving to an archived account starts tracking it from its last imported balance without asking first. A balance that is out of date is fixed with **Set balance**.
