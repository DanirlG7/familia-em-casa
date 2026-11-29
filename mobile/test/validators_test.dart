import 'package:flutter_test/flutter_test.dart';
import 'package:familia_localizacao/core/validators.dart';
import 'package:familia_localizacao/features/auth/auth_service.dart';

void main() {
  test('nome', () {
    expect(Validators.nome(''), isNotNull);
    expect(Validators.nome('Ana'), isNull);
    expect(Validators.nome('a' * 61), isNotNull);
  });
  test('email', () {
    expect(Validators.email('x'), isNotNull);
    expect(Validators.email('ana@teste.local'), isNull);
  });
  test('senha', () {
    expect(Validators.senha('1234567'), isNotNull);
    expect(Validators.senha('12345678'), isNull);
  });
  test('tradução de erros', () {
    expect(AuthService.traduzir('invalid-credential'), 'E-mail ou senha incorretos.');
    expect(AuthService.traduzir('email-already-in-use'), contains('cadastrado'));
  });
}
