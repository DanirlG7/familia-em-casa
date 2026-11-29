import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:familia_localizacao/features/sharing/invite_code.dart';

void main() {
  test('gera 10 caracteres sem símbolos ambíguos', () {
    final rng = Random(1);
    for (var i = 0; i < 200; i++) {
      final c = InviteCode.gerar(rng);
      expect(c.length, 10);
      expect(RegExp(r'^[A-HJKMNP-Z2-9]{10}$').hasMatch(c), isTrue);
    }
  });

  test('normaliza entrada do usuário', () {
    expect(InviteCode.normalizar('abcde-fghjk'), 'ABCDEFGHJK');
    expect(InviteCode.normalizar(' abcde fghjk '), 'ABCDEFGHJK');
    expect(InviteCode.normalizar('abc'), isNull);
  });

  test('formata com hífen', () {
    expect(InviteCode.formatar('ABCDEFGHJK'), 'ABCDE-FGHJK');
  });
}
