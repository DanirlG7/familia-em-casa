import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import '../../core/api_config.dart';

class AdminConnectionItem {
  AdminConnectionItem({
    required this.id,
    required this.tipo,
    required this.donoNome,
    required this.membroNome,
    required this.autorNome,
    required this.motivo,
    required this.ts,
  });

  final String id;
  final String tipo;
  final String donoNome;
  final String membroNome;
  final String autorNome;
  final String motivo;
  final int ts;

  factory AdminConnectionItem.fromJson(Map<String, dynamic> json) {
    return AdminConnectionItem(
      id: json['id'] as String? ?? '',
      tipo: json['tipo'] as String? ?? 'cancelamento',
      donoNome: json['donoNome'] as String? ?? 'Familiar',
      membroNome: json['membroNome'] as String? ?? 'Familiar',
      autorNome: json['autorNome'] as String? ?? 'Familiar',
      motivo: json['motivo'] as String? ?? '',
      ts: (json['ts'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminViewItem {
  AdminViewItem({
    required this.id,
    required this.viewerNome,
    required this.targetNome,
    required this.plataforma,
    required this.ts,
  });

  final String id;
  final String viewerNome;
  final String targetNome;
  final String plataforma;
  final int ts;

  factory AdminViewItem.fromJson(Map<String, dynamic> json) {
    return AdminViewItem(
      id: json['id'] as String? ?? '',
      viewerNome: json['viewerNome'] as String? ?? 'Familiar',
      targetNome: json['targetNome'] as String? ?? 'Familiar',
      plataforma: json['plataforma'] as String? ?? 'App',
      ts: (json['ts'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminUserItem {
  AdminUserItem({
    required this.uid,
    required this.nome,
    required this.email,
    required this.status,
    required this.autorizados,
    required this.canceladoRecente,
    this.ultimoCancelamento,
  });

  final String uid;
  final String nome;
  final String email;
  final String status;
  final int autorizados;
  final bool canceladoRecente;
  final String? ultimoCancelamento;

  factory AdminUserItem.fromJson(Map<String, dynamic> json) {
    return AdminUserItem(
      uid: json['uid'] as String? ?? '',
      nome: json['nome'] as String? ?? json['email'] as String? ?? 'Familiar',
      email: json['email'] as String? ?? '',
      status: json['status'] as String? ?? 'encerrado',
      autorizados: (json['autorizados'] as num?)?.toInt() ?? 0,
      canceladoRecente: json['canceladoRecente'] as bool? ?? false,
      ultimoCancelamento: json['ultimoCancelamento'] as String?,
    );
  }
}

class AdminSummary {
  AdminSummary({
    required this.total,
    required this.ativos,
    required this.pausados,
    required this.cancelamentos,
    required this.visualizacoes,
    required this.recentConnections,
    required this.recentViews,
    required this.users,
  });

  final int total;
  final int ativos;
  final int pausados;
  final int cancelamentos;
  final int visualizacoes;
  final List<AdminConnectionItem> recentConnections;
  final List<AdminViewItem> recentViews;
  final List<AdminUserItem> users;

  factory AdminSummary.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] as Map<String, dynamic>? ?? {};
    final rawConns = (json['connections'] as List<dynamic>?) ?? [];
    final rawViews = (json['views'] as List<dynamic>?) ?? [];
    final rawUsers = (json['users'] as List<dynamic>?) ?? [];

    return AdminSummary(
      total: (stats['total'] as num?)?.toInt() ?? rawUsers.length,
      ativos: (stats['ativos'] as num?)?.toInt() ?? 0,
      pausados: (stats['pausados'] as num?)?.toInt() ?? 0,
      cancelamentos: (stats['cancelamentos'] as num?)?.toInt() ?? 0,
      visualizacoes: (stats['visualizacoes'] as num?)?.toInt() ?? rawViews.length,
      recentConnections: rawConns
          .take(10)
          .map((e) => AdminConnectionItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      recentViews: rawViews
          .take(10)
          .map((e) => AdminViewItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      users: rawUsers
          .map((e) => AdminUserItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AdminService {
  static final instance = AdminService();

  Future<AdminSummary?> checkAndFetch() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return null;
      final token = await user.getIdToken();
      if (token == null) return null;

      final url = Uri.parse('$effectiveApiUrl/api/admin/users');
      final res = await http.get(url, headers: {
        'Authorization': 'Bearer $token',
      }).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return AdminSummary.fromJson(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
