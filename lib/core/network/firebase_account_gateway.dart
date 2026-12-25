import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../feature/auth/model/account.dart';

class FirebaseAccountGateway implements AuthGateway {
  FirebaseAccountGateway(this._auth, this._db);

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  bool _demo = false;

  @override
  Future<Account?> restoreSession() async {
    if (_demo) return Account.demo;
    final user = await _auth.authStateChanges().first;
    if (user == null) return null;
    return _profile(user);
  }

  @override
  Future<void> saveSession(Account? account) async {
    if (account == null || account.isDemo) await _auth.signOut();
    _demo = account?.isDemo ?? false;
  }

  @override
  Future<Account?> signIn(String email, String password) => _authenticate(
    () => _auth.signInWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<Account?> register(String name, String email, String password) =>
      _authenticate(
        () => _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        ),
        name: name,
      );

  Future<Account> _authenticate(
    Future<UserCredential> Function() action, {
    String? name,
  }) async {
    try {
      final credential = await action();
      return await _profile(credential.user!, name: name);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(switch (error.code) {
        'invalid-credential' ||
        'user-not-found' ||
        'wrong-password' ||
        'user-disabled' ||
        'INVALID_LOGIN_CREDENTIALS' => 'invalid_login',
        'invalid-email' => 'invalid_email',
        'email-already-in-use' => 'email_used',
        'weak-password' => 'invalid_password',
        'too-many-requests' => 'auth_rate_limit',
        _ => 'auth_storage_error',
      });
    }
  }

  Future<Account> _profile(User user, {String? name}) async {
    final ref = _db.collection('accounts').doc(user.uid);
    try {
      final token = await user.getIdTokenResult();
      if (token.claims?['admin'] == true) {
        throw const AuthFailure('admin_portal_only');
      }
      final existing = await ref.get(const GetOptions(source: Source.server));
      final profile =
          existing.data() ??
          await _db.runTransaction<Map<String, dynamic>>((transaction) async {
            final current = (await transaction.get(ref)).data();
            if (current != null) return current;
            final data = <String, dynamic>{
              'name': name ?? user.displayName ?? user.email!.split('@').first,
              'role': AccountRole.user.name,
            };
            transaction.set(ref, data);
            return data;
          });
      return Account(
        id: user.uid,
        name: profile['name'] as String,
        email: user.email!,
        role: AccountRole.values.byName(profile['role'] as String),
      );
    } on Exception {
      await _auth.signOut();
      rethrow;
    }
  }
}
