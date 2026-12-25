enum AccountRole { user, doctor }

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.email,
    this.role = AccountRole.user,
  });

  static const demo = Account(id: 'demo', name: '', email: '');

  final String id;
  final String name;
  final String email;
  final AccountRole role;

  bool get isDemo => id == demo.id;
}

class AuthFailure implements Exception {
  const AuthFailure(this.messageKey);

  final String messageKey;
}

abstract interface class AuthGateway {
  Future<Account?> restoreSession();
  Future<void> saveSession(Account? account);
  Future<Account?> signIn(String email, String password);
  Future<Account?> register(String name, String email, String password);
}
