class AuthService {
  static const String demoEmail    = 'demo@gharkharcha.com';
  static const String demoPassword = 'Demo@1234';

  Future<bool> login(String email, String password) async {
    await Future.delayed(const Duration(milliseconds: 800));
    return email == demoEmail && password == demoPassword;
  }
}
