import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// [file] is null while automatic backup is off. [failed] is about the
/// latest attempt; [last] is the latest that worked.
typedef BackupStatus = ({
  String? file,
  DateTime? last,
  bool failed,
  bool encrypted,
});

/// Keeps one file the user chose, on the phone or in a cloud app, up to date
/// with the budget data. Android only.
class AutoBackup {
  const AutoBackup();

  static const _channel = MethodChannel('mybudget/auto_backup');

  Future<BackupStatus> status() async {
    final row = (await _channel.invokeMapMethod<String, dynamic>('status'))!;
    final last = row['last'] as int;
    return (
      file: row['file'] as String?,
      last: last == 0 ? null : DateTime.fromMillisecondsSinceEpoch(last),
      failed: row['failed'] as bool,
      encrypted: row['encrypted'] as bool,
    );
  }

  /// Asks where to keep the file; false when the user backs out. An empty
  /// [password] leaves the file readable.
  Future<bool> choose(String password) async =>
      (await _channel.invokeMethod<bool>('choose', {'password': password}))!;

  /// Writes [data] if it changed since the last backup; false on failure.
  Future<bool> run(String data) async =>
      (await _channel.invokeMethod<bool>('run', {'data': data}))!;

  /// Stops backing up. The file stays where it is.
  Future<void> off() => _channel.invokeMethod<void>('off');

  /// Opens an encrypted backup [file]; null when the password is wrong or
  /// the file is damaged.
  Future<String?> decrypt(Map<Object?, Object?> file, String password) async {
    try {
      return await _channel.invokeMethod<String>('decrypt', {
        for (final key in ['iterations', 'salt', 'iv', 'data']) key: file[key],
        'password': password,
      });
    } on PlatformException {
      return null;
    }
  }
}

/// Asks for a backup password; null when cancelled. A [creating] password
/// may be empty for no encryption, and otherwise needs 8 characters.
/// It is shown as typed: a typo would lock the user out of the file.
Future<String?> askBackupPassword(
  BuildContext context, {
  required bool creating,
}) {
  var text = '';
  String? error;
  return showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, update) => AlertDialog(
        title: Text(creating ? 'Automatic backup' : 'Backup password'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              creating
                  ? 'Choose where to keep the backup file. Margin updates it '
                        'when you leave the app after a change. Pick a cloud '
                        'app such as Drive if the backup should survive a '
                        'lost phone.'
                  : 'This backup is encrypted. Enter the password you set for '
                        'automatic backup.',
            ),
            const SizedBox(height: 12),
            TextField(
              autofocus: !creating,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: creating ? 'Password (optional)' : 'Password',
                helperText: creating
                    ? 'Without one, anyone who opens the file can read it. '
                          'Margin can’t recover a forgotten password.'
                    : null,
                helperMaxLines: 4,
                errorText: error,
              ),
              onChanged: (value) => text = value,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (creating && text.isNotEmpty && text.length < 8) {
                update(() => error = 'Use at least 8 characters.');
                return;
              }
              Navigator.pop(dialog, text);
            },
            child: Text(creating ? 'Choose file' : 'Open'),
          ),
        ],
      ),
    ),
  );
}
