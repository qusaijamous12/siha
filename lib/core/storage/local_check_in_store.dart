import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../feature/check_in/model/check_in_history.dart';
import 'check_in_codec.dart';

class LocalCheckInStore implements CheckInStore {
  const LocalCheckInStore(this._storage);

  final FlutterSecureStorage _storage;

  String _key(String accountId) =>
      'check-in.v1.${sha256.convert(utf8.encode(accountId))}';

  @override
  Future<CheckInHistory?> load(String accountId) async {
    final saved = await _storage.read(key: _key(accountId));
    if (saved == null) return null;
    final json = jsonDecode(saved) as Map<String, dynamic>;
    return decodeCheckIn(json);
  }

  Future<void> save(String accountId, CheckInHistory history) => _storage.write(
    key: _key(accountId),
    value: jsonEncode(encodeCheckIn(history)),
  );

  @override
  Future<CheckInHistory> update(
    String accountId,
    CheckInHistory Function(CheckInHistory?) change,
  ) async {
    final next = change(await load(accountId));
    await save(accountId, next);
    return next;
  }
}
