class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? nome(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Informe seu nome';
    if (t.length > 60) return 'Máximo de 60 caracteres';
    return null;
  }

  static String? email(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Informe seu e-mail';
    if (!_email.hasMatch(t)) return 'E-mail inválido';
    return null;
  }

  static String? senha(String? v) {
    final t = v ?? '';
    if (t.isEmpty) return 'Informe a senha';
    if (t.length < 8) return 'Use pelo menos 8 caracteres';
    return null;
  }
}
