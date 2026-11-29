import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseDatabase? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseDatabase.instance;

  final FirebaseAuth _auth;
  final FirebaseDatabase _db;

  Stream<User?> get authState => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<void> signIn(String email, String senha) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email.trim(), password: senha);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(traduzir(e.code));
    }
  }

  /// Cria a conta e o perfil inicial. O compartilhamento nasce ENCERRADO:
  /// só começa quando a própria pessoa ativar (regra de privacidade).
  Future<void> register({
    required String nome,
    required String email,
    required String senha,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: senha,
      );
      final user = cred.user!;
      await user.updateDisplayName(nome.trim());
      await _db.ref('users/${user.uid}').set({'nome': nome.trim()});
      await _db.ref('sharing/${user.uid}').set({'status': 'encerrado'});
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(traduzir(e.code));
    } on FirebaseException {
      throw const AuthFailure('Conta criada, mas não foi possível salvar o perfil. Entre novamente.');
    }
  }

  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      // Não revela se o e-mail existe.
      if (e.code == 'user-not-found') return;
      throw AuthFailure(traduzir(e.code));
    }
  }

  /// Repara contas cujo perfil não foi gravado (ex.: queda de rede logo após o cadastro).
  Future<void> ensureProfile() async {
    final u = _auth.currentUser;
    if (u == null) return;
    try {
      final tem = await _db.ref('users/${u.uid}/nome').get();
      if (!tem.exists) {
        final dn = u.displayName?.trim() ?? '';
        var nome = dn.isNotEmpty ? dn : (u.email?.split('@').first ?? 'Familiar');
        if (nome.length > 60) nome = nome.substring(0, 60);
        await _db.ref('users/${u.uid}').update({'nome': nome});
      }
      final st = await _db.ref('sharing/${u.uid}/status').get();
      if (!st.exists) await _db.ref('sharing/${u.uid}/status').set('encerrado');
    } on FirebaseException {
      // Sem conexão agora: tenta de novo na próxima abertura.
    }
  }

  Future<void> signOut() => _auth.signOut();

  static String traduzir(String code) {
    switch (code) {
      case 'invalid-email':
        return 'E-mail inválido.';
      case 'user-disabled':
        return 'Esta conta foi desativada.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-mail ou senha incorretos.';
      case 'email-already-in-use':
        return 'Este e-mail já está cadastrado.';
      case 'weak-password':
        return 'Senha fraca. Use pelo menos 8 caracteres.';
      case 'too-many-requests':
        return 'Muitas tentativas. Aguarde um pouco e tente de novo.';
      case 'network-request-failed':
        return 'Sem conexão. Verifique a internet.';
      default:
        return 'Não foi possível concluir. Tente novamente.';
    }
  }
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}
