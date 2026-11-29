import 'package:flutter/material.dart';

import '../../core/validators.dart';
import 'auth_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.auth});
  final AuthService auth;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  final _confirma = TextEditingController();
  bool _adulto = false;
  bool _ciente = false;
  bool _loading = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    _senha.dispose();
    _confirma.dispose();
    super.dispose();
  }

  Future<void> _criar() async {
    if (!_form.currentState!.validate()) return;
    if (!_adulto || !_ciente) {
      setState(() => _erro = 'Marque as duas confirmações para continuar.');
      return;
    }
    setState(() { _loading = true; _erro = null; });
    try {
      await widget.auth.register(nome: _nome.text, email: _email.text, senha: _senha.text);
      // O AuthGate troca de tela sozinho; fechamos a rota de cadastro.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _erro = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Criar conta')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _nome,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Nome (como a família te vê)', border: OutlineInputBorder()),
                      validator: Validators.nome,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'E-mail', border: OutlineInputBorder()),
                      validator: Validators.email,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _senha,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Senha (mín. 8 caracteres)', border: OutlineInputBorder()),
                      validator: Validators.senha,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _confirma,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Repita a senha', border: OutlineInputBorder()),
                      validator: (v) => v != _senha.text ? 'As senhas não conferem' : null,
                    ),
                    const SizedBox(height: 16),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _adulto,
                      onChanged: (v) => setState(() => _adulto = v ?? false),
                      title: const Text('Tenho 18 anos ou mais.'),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _ciente,
                      onChanged: (v) => setState(() => _ciente = v ?? false),
                      title: const Text(
                        'Entendo que minha localização só é compartilhada quando eu ativar, '
                        'e que o administrador da hospedagem pode ter acesso técnico aos dados '
                        'guardados no banco. O app não é um serviço de emergência.',
                      ),
                    ),
                    if (_erro != null) ...[
                      const SizedBox(height: 8),
                      Text(_erro!, style: TextStyle(color: cs.error)),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _loading ? null : _criar,
                      child: _loading
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Criar conta'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
