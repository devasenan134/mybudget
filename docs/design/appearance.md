# Appearance

How Margin looks, and the rules that keep its pages alike. The code is in `lib/ivy_style.dart` (theme, amounts, category colors), `lib/appearance.dart` (accents, Liquid Glass, app icon) and `lib/motion.dart`.

## What the user can choose

Settings › Appearance has:

- **Theme**: System, Light or Dark.
- **Accent**: six colors for selection, switches and links. Each has a darker step for light mode and a lighter one for dark mode.
- **Liquid Glass**: on or off.
- **App icon**: Classic or Glass. Android swaps the launcher icon, which can close the app for a moment.

## Rules for every page

- Cards have a radius of 16, and filled controls such as switches between views have 8. Spacing follows a 4-pixel grid.
- Pages read their colors from `IvyColors`, so light and dark stay consistent. The accent marks selection, not decoration.
- Show a standalone amount with `MoneyText`. It draws the currency sign and cents smaller, but never below 11.
- The three columns of the app icon appear once, on the Safe to spend card.

## Liquid Glass

- Only controls that float over content are glass: the tab bar, and the month bar on Overview. Both use the `Glass` widget, which blurs what is underneath and draws a bright edge.
- Cards, sheets and dialogs stay solid, so an amount is never read through glass.
- The + button is a solid accent circle, because glass on glass is hard to read.
- `GlassBackdrop` tints the top of the page with the accent and fades to the normal background. Content fades into that tint behind the month bar.
- With high contrast on, the glass turns solid.

## Tab bar

`TabBarButtonLocation` centers the + button between Overview and Accounts in both styles. Lists end with `listEnd` in `lib/main.dart`, which leaves room for the floating bar and the system bar.

## Checks when changing the look

- Compare light and dark, with Liquid Glass on and off.
- Scroll Overview so that a dark and a light tile pass under both bars. The text on them stays readable.
- The last card on a page scrolls clear of the tab bar, with gesture and three-button navigation.
- Try large text on a narrow phone, and Android animations removed.
