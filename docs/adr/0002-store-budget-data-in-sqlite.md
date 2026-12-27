# Store budget data in an on-device SQLite database

Up to 0.6.0 MyBudget kept everything in SharedPreferences as JSON: the imported bank snapshot, classification edits, categories and account settings. That was fine while the app only read bank data. Manual accounts, planned payments, budgets and loans need records that link to each other, and many small writes. Rewriting one JSON blob on every change gets slower as data grows, and a failed write can lose more than the change itself. From phase 2 the data lives in SQLite on the phone. A one-time migration copies the snapshot, edits, categories, styles and account settings across, and nothing leaves the device ([ADR 0001](0001-keep-financial-data-on-device.md)).

## Considered Options

- **Keep SharedPreferences JSON**: no migration, but the problems above get worse with each feature.
- **A synced or cloud database**: would give backup and multiple devices, but breaks ADR 0001's single-phone, no-login scope. Backup is planned as an export file instead.
