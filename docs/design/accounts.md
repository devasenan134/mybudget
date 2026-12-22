# Accounts page implementation brief

Accounts brings balances, account activity, overview selection and connection controls into one page.

## MyBudget direction

- Bring account names, institution, currency and latest imported balance together on compact, tappable cards. Apply MyBudget’s own color and typography.
- Show a balance summary separately for each available currency. Clearly label which accounts count toward the overview. Account inclusion changes overview reporting and leaves account activity available.
- Show a one-line bank sync status that opens Settings. SimpleFin connection controls (connect, refresh, replace token, disconnect, sample-data switching) live in Settings. Keep the cached accounts visible when a refresh fails or a connection is disconnected.
- Use modest motion for taps and changes in connection status. Keep controls reachable with large text and reduced motion. Use the existing account activity and category management flows.

## Parallel ownership

Build the Accounts presentation in new Accounts-specific Dart files and focused widget tests. The Monthly overview developer owns changes to the shared wallet and reporting flow. Leave the shared integration point in `lib/main.dart` for coordination after the first pass. Use the existing Account model and bank actions. Preserve the [on-device storage decision](../adr/0001-keep-financial-data-on-device.md).

## Acceptance

Verify separate CAD and USD totals, account navigation, overview inclusion, and presentation for unconnected, syncing, partial-data and disconnected states. Use sample or public demo data. Report the integration changes needed and test results before requesting access to shared files.
