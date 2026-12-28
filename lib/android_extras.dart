import 'package:flutter/services.dart';

import 'wallet_models.dart';

/// Launcher shortcuts, the Quick Settings tile and the quick-add widget open
/// the app with an "add" request: 'expense', 'income' or 'transfer'. The
/// bank alert notification sends [alerts].
class LaunchActions {
  const LaunchActions._();

  static const channel = MethodChannel('mybudget/launch');

  /// Opens the bank alert inbox.
  static const alerts = 'alerts';

  static Kind? kindOf(Object? name) => switch (name) {
    'expense' => Kind.expense,
    'income' => Kind.income,
    'transfer' => Kind.transfer,
    _ => null,
  };

  /// The request the app was started with, once; null when there is none or
  /// off Android.
  static Future<String?> initial() async {
    try {
      return await channel.invokeMethod<String>('initial');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Calls [onRequest] for requests that arrive while the app is running.
  static void listen(void Function(String request) onRequest) =>
      channel.setMethodCallHandler((call) async {
        if (call.method == 'add') onRequest(call.arguments as String);
      });

  static void stop() => channel.setMethodCallHandler(null);
}

/// What the home-screen balance widget shows. Amounts arrive already
/// formatted, or as dots when they are hidden.
typedef WidgetSnapshot = ({String label, String balance, String detail});

/// Sends the balance widget its text. Nothing happens off Android.
class HomeWidgets {
  const HomeWidgets._();

  static const channel = MethodChannel('mybudget/widgets');
  static WidgetSnapshot? _sent;

  static Future<void> update(WidgetSnapshot snapshot) async {
    if (snapshot == _sent) return;
    _sent = snapshot;
    try {
      await channel.invokeMethod<void>('update', {
        'label': snapshot.label,
        'balance': snapshot.balance,
        'detail': snapshot.detail,
      });
    } on MissingPluginException {
      // Not on Android, or in tests.
    } on PlatformException {
      _sent = null;
    }
  }
}
