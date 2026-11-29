import 'dart:math';

/// Código de convite: 10 caracteres, sem letras/números que se confundem (I, L, O, 0, 1).
class InviteCode {
  static const _alfabeto = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const tamanho = 10;

  static String gerar([Random? rng]) {
    final r = rng ?? Random.secure();
    return List.generate(tamanho, (_) => _alfabeto[r.nextInt(_alfabeto.length)]).join();
  }

  /// Aceita "abcde-fghjk", com espaços etc. Retorna null se não tiver o tamanho certo.
  static String? normalizar(String entrada) {
    final t = entrada.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return t.length == tamanho ? t : null;
  }

  static String formatar(String c) => '${c.substring(0, 5)}-${c.substring(5)}';
}
