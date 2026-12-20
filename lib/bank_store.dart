import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'simplefin.dart';

class BankStore {
  BankStore(this.preferences, this.bridge, this.secureStorage);

  final SharedPreferences preferences;
  final SimpleFin bridge;
  final FlutterSecureStorage secureStorage;
  static const _accessKey = 'simplefin.access';
  static const _snapshotKey = 'simplefin.snapshot';
  static const _attemptKey = 'simplefin.lastAttempt';

  Future<Uri?> access() async {
    final raw = await secureStorage.read(key: _accessKey);
    return raw == null ? null : Uri.parse(raw);
  }

  Future<Uri> connect(String token) async {
    final access = await bridge.claim(token);
    await secureStorage.write(key: _accessKey, value: access.toString());
    return access;
  }

  Future<void> disconnect() => secureStorage.delete(key: _accessKey);

  Map<String, dynamic> readSnapshot() =>
      jsonDecode(preferences.getString(_snapshotKey) ?? '{}')
          as Map<String, dynamic>;

  Future<void> saveSnapshot(Map<String, dynamic> snapshot) async {
    if (!await preferences.setString(_snapshotKey, jsonEncode(snapshot))) {
      throw const BridgeException(
        'The updated bank data could not be saved on this device.',
      );
    }
  }

  DateTime? get lastAttempt => _readDate(preferences.getString(_attemptKey));

  Future<void> recordAttempt(DateTime now) async {
    await preferences.setString(_attemptKey, now.toIso8601String());
  }
}

DateTime? _readDate(String? raw) => raw == null ? null : DateTime.tryParse(raw);
