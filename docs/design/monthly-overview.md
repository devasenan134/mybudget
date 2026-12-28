# Monthly overview implementation brief

Start here. The [page map](page-map.md) lists later screens. The [glossary](../../GLOSSARY.md) and [on-device storage decision](../adr/0001-keep-financial-data-on-device.md) govern behavior and ownership.

## MyBudget page direction

| Region | Proposed behavior |
| --- | --- |
| Period | Show month and currency together, with visible previous/next controls. Tap the month to choose another imported month. Disable arrows at the coverage limits. Keep the selected period visible in a compact header when scrolling. |
| Overview slides | The first slide totals shown accounts in the selected currency by the type chosen in Settings › Accounts: Chequing and Credit in the same tiles as Income and Spending, and Savings below when there is a savings account. Untracked accounts count at their last imported balance, with a note. Totals open Accounts; a tile with no matching account says Set up and opens Settings › Accounts. Swipe or tap Income & spending for the second slide, which shows the period panels and net cash flow. |
| Income and spending | Use the existing MyBudget tinted cards and directional icons. Each card opens the exact posted entries behind its amount, with period and currency carried over. Show Unclassified inflows when it affects net cash flow. |
| Spending breakdown | Show a ring with the top three categories; the card opens the Spending chart, which ranks every category and opens its contributing entries. Place data coverage warnings ahead of the breakdown where they are visible without opening settings. Keep the existing Transactions destination for browsing activity. |
| Motion | Use a short, interruptible header transition driven by scroll state. Keep the currency and month operable throughout. Preserve scroll position after returning from a summary drill-down. Honor reduced motion and keep screen-reader focus steady. |

Maintain MyBudget’s lavender summary and green and clay flow cards, with its own spacing, typography and navigation. Pair every color with a visible label or icon. Use side-by-side cards at ordinary phone widths and stack them when text scaling requires it.

## Architecture to review before implementation

The deletion test points to Monthly overview reporting. Today `lib/main.dart` selects eligible transactions independently in `overview()` and the scoped `transactions()` view. Selection, classification, totals and contributors can drift during redesign. A deeper reporting module would own the arithmetic and the definition of contributing transactions. The visual module would retain layout, motion and navigation. Scope selection and the interface are for the architecture discussion.

## Acceptance checks for Claude

- Same selected month, currency, Overview accounts and classifications yield the same posted totals before and after the redesign.
- Every Income, Spending, Unclassified inflows and category drill-down reconciles with its displayed amount. Verify a confirmed Transfer, a Refund, a pending entry and an excluded account. Account activity continues to show its own entries, including pending ones.
- Previous month, next month and the picker keep the selected currency and never imply history that was unavailable. Latest account balance remains independent of the displayed month.
- The compact header is stable during slow scroll, fast reversal and large text. Reduced-motion users can operate the page without animation. Review compact and expanded states on Android.
- Exercise sample data, archived demo data, and a reviewed alert. The alert contributes on its confirmed posting date after it is saved. Archived accounts count at their last imported balance, with a note.
