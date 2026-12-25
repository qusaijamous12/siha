import 'package:cloud_firestore/cloud_firestore.dart';

import '../../feature/auth/model/account.dart';
import '../../feature/check_in/model/check_in_history.dart';
import 'check_in_codec.dart';

class FirebaseCheckInStore implements CheckInStore {
  const FirebaseCheckInStore(this._db, this._demo);

  final FirebaseFirestore _db;
  final CheckInStore _demo;

  DocumentReference<Map<String, dynamic>> _history(String uid) =>
      _db.collection('accounts').doc(uid).collection('checkIns').doc('history');

  @override
  Future<CheckInHistory?> load(String accountId) async {
    if (accountId == Account.demo.id) return _demo.load(accountId);
    final data = (await _history(
      accountId,
    ).get(const GetOptions(source: Source.server))).data();
    return data == null ? null : decodeCheckIn(data);
  }

  @override
  Future<CheckInHistory> update(
    String accountId,
    CheckInHistory Function(CheckInHistory?) change,
  ) async {
    if (accountId == Account.demo.id) return _demo.update(accountId, change);
    final ref = _history(accountId);
    return _db.runTransaction((transaction) async {
      final data = (await transaction.get(ref)).data();
      final next = change(data == null ? null : decodeCheckIn(data));
      transaction.set(ref, encodeCheckIn(next));
      return next;
    });
  }
}
