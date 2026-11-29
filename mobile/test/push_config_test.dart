import 'package:flutter_test/flutter_test.dart';
import 'package:familia_localizacao/core/api_config.dart';

void main() {
  test('push desligado por padrão (sem API_BASE_URL)', () {
    expect(kApiBaseUrl, isEmpty);
    expect(kPushAtivo, isFalse);
  });
}
