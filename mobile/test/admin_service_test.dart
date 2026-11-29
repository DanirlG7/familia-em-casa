import 'package:flutter_test/flutter_test.dart';
import 'package:familia_localizacao/features/admin/admin_service.dart';

void main() {
  test('AdminSummary decodifica json corretamente', () {
    final mockJson = {
      'stats': {
        'total': 5,
        'ativos': 3,
        'pausados': 1,
        'cancelamentos': 2,
        'visualizacoes': 10,
      },
      'connections': [
        {
          'id': 'c1',
          'tipo': 'cancelamento',
          'donoNome': 'Ana',
          'membroNome': 'Bruno',
          'autorNome': 'Ana',
          'motivo': 'dono_removeu',
          'ts': 1732800000000,
        }
      ],
      'views': [
        {
          'id': 'v1',
          'viewerNome': 'Maria',
          'targetNome': 'Ana',
          'plataforma': 'Android',
          'ts': 1732800100000,
        }
      ],
      'users': [
        {
          'uid': 'u1',
          'nome': 'Ana',
          'email': 'ana@teste.com',
          'status': 'ativo',
          'autorizados': 1,
          'canceladoRecente': true,
          'ultimoCancelamento': 'Cancelou com Bruno',
        }
      ]
    };

    final summary = AdminSummary.fromJson(mockJson);
    expect(summary.total, 5);
    expect(summary.ativos, 3);
    expect(summary.cancelamentos, 2);
    expect(summary.visualizacoes, 10);
    expect(summary.recentConnections.length, 1);
    expect(summary.recentConnections.first.donoNome, 'Ana');
    expect(summary.recentViews.length, 1);
    expect(summary.recentViews.first.viewerNome, 'Maria');
    expect(summary.users.length, 1);
    expect(summary.users.first.canceladoRecente, isTrue);
  });
}
