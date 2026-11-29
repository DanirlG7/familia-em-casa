import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

import 'invite_code.dart';

class SharingFailure implements Exception {
  const SharingFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Convites e escolha de quem pode ver a localização.
/// Regra de ouro: quem decide compartilhar é SEMPRE o dono. O convidado só
/// aceita o convite; o dono aprova (ou recusa) em seguida.
class SharingService {
  SharingService({FirebaseDatabase? db, FirebaseAuth? auth})
      : _db = db ?? FirebaseDatabase.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseDatabase _db;
  final FirebaseAuth _auth;

  String get _uid => _auth.currentUser!.uid;
  String get _meuNome {
    final u = _auth.currentUser!;
    final n = u.displayName?.trim();
    return (n == null || n.isEmpty) ? (u.email ?? 'Familiar') : n;
  }

  static const _duracaoConvite = Duration(hours: 48);

  // ---------- Convites (lado de quem convida) ----------

  Future<String> criarConvite() async {
    final code = InviteCode.gerar();
    final expira = DateTime.now().add(_duracaoConvite).millisecondsSinceEpoch;
    try {
      await _db.ref('invites/$code').set({
        'de': _uid,
        'deNome': _meuNome,
        'expira': expira,
        'usado': false,
      });
      await _db.ref('my_invites/$_uid/$code').set(true);
    } on FirebaseException {
      throw const SharingFailure('Não foi possível criar o convite. Tente novamente.');
    }
    return code;
  }

  Stream<List<String>> meusConvites() => _db
      .ref('my_invites/$_uid')
      .onValue
      .map((e) => _chaves(e.snapshot.value));

  Stream<DatabaseEvent> convite(String code) => _db.ref('invites/$code').onValue;

  /// Dono aprova: libera a leitura para o convidado e apaga o convite (uma gravação atômica).
  Future<void> aprovar({required String code, required String viewerUid, required String viewerNome}) async {
    final evKey = _db.ref('audit_connections').push().key;
    try {
      await _db.ref().update({
        'sharing/$_uid/autorizados/$viewerUid': true,
        'sharing/$_uid/nomes/$viewerUid': viewerNome,
        'shared_with_me/$viewerUid/$_uid': true,
        'invites/$code': null,
        'my_invites/$_uid/$code': null,
        if (evKey != null)
          'audit_connections/$evKey': {
            'tipo': 'vinculo_criado',
            'autor': _uid,
            'autorNome': _meuNome,
            'donoUid': _uid,
            'donoNome': _meuNome,
            'membroUid': viewerUid,
            'membroNome': viewerNome,
            'ts': ServerValue.timestamp,
            'motivo': 'convite_aprovado',
          },
      });
    } on FirebaseException {
      throw const SharingFailure('Não foi possível aprovar. Tente novamente.');
    }
  }

  /// Recusar um pedido ou cancelar/remover um convite.
  Future<void> removerConvite(String code) => _db.ref().update({
        'invites/$code': null,
        'my_invites/$_uid/$code': null,
      });

  /// Limpa só o registro local de um convite que já não existe.
  Future<void> limparConviteLocal(String code) => _db.ref('my_invites/$_uid/$code').remove();

  // ---------- Quem pode ver minha localização ----------

  /// uid do autorizado -> nome.
  Stream<Map<String, String>> autorizados() => _db.ref('sharing/$_uid').onValue.map((e) {
        final v = e.snapshot.value;
        if (v is! Map) return <String, String>{};
        final aut = v['autorizados'];
        final nomes = v['nomes'];
        if (aut is! Map) return <String, String>{};
        return {
          for (final uid in aut.keys)
            uid as String: (nomes is Map ? nomes[uid] as String? : null) ?? 'Familiar',
        };
      });

  /// Remove o acesso. A regra do banco passa a negar a leitura imediatamente.
  Future<void> revogar(String viewerUid) async {
    final evKey = _db.ref('audit_connections').push().key;
    await _db.ref().update({
      'sharing/$_uid/autorizados/$viewerUid': null,
      'sharing/$_uid/nomes/$viewerUid': null,
      'shared_with_me/$viewerUid/$_uid': null,
      if (evKey != null)
        'audit_connections/$evKey': {
          'tipo': 'cancelamento',
          'autor': _uid,
          'autorNome': _meuNome,
          'canceladoPor': _uid,
          'donoUid': _uid,
          'donoNome': _meuNome,
          'membroUid': viewerUid,
          'ts': ServerValue.timestamp,
          'motivo': 'dono_removeu_pelo_app',
        },
    });
  }

  // ---------- Quem compartilha comigo ----------

  Stream<List<String>> compartilhamComigo() => _db
      .ref('shared_with_me/$_uid')
      .onValue
      .map((e) => _chaves(e.snapshot.value));

  Stream<String?> nomeDe(String uid) =>
      _db.ref('users/$uid/nome').onValue.map((e) => e.snapshot.value as String?);

  /// O próprio autorizado pode deixar de ver alguém.
  Future<void> pararDeVer(String ownerUid) async {
    final evKey = _db.ref('audit_connections').push().key;
    await _db.ref().update({
      'sharing/$ownerUid/autorizados/$_uid': null,
      'sharing/$ownerUid/nomes/$_uid': null,
      'shared_with_me/$_uid/$ownerUid': null,
      if (evKey != null)
        'audit_connections/$evKey': {
          'tipo': 'cancelamento',
          'autor': _uid,
          'autorNome': _meuNome,
          'canceladoPor': _uid,
          'donoUid': ownerUid,
          'membroUid': _uid,
          'membroNome': _meuNome,
          'ts': ServerValue.timestamp,
          'motivo': 'membro_cancelou_pelo_app',
        },
    });
  }

  // ---------- Convites (lado de quem recebe) ----------

  /// Retorna o nome de quem convidou. O acesso só vale quando essa pessoa aprovar.
  Future<String> aceitarConvite(String entrada) async {
    final code = InviteCode.normalizar(entrada);
    if (code == null) throw const SharingFailure('Código inválido. Ele tem 10 caracteres.');

    final snap = await _db.ref('invites/$code').get();
    final v = snap.value;
    if (v is! Map) throw const SharingFailure('Convite não encontrado.');
    if (v['de'] == _uid) throw const SharingFailure('Este é o seu próprio convite.');
    if (v['usado'] == true) throw const SharingFailure('Este convite já foi usado.');
    final expira = (v['expira'] as num?)?.toInt() ?? 0;
    if (DateTime.now().millisecondsSinceEpoch > expira) {
      throw const SharingFailure('Este convite expirou. Peça um novo.');
    }

    try {
      await _db.ref('invites/$code').update({
        'usado': true,
        'aceitoPor': _uid,
        'aceitoNome': _meuNome,
      });
    } on FirebaseException {
      throw const SharingFailure('Não foi possível aceitar (o convite pode ter expirado ou sido usado).');
    }
    return (v['deNome'] as String?) ?? 'o familiar';
  }

  List<String> _chaves(Object? v) => v is Map ? v.keys.cast<String>().toList() : <String>[];
}
