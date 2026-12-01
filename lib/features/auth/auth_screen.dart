import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/config.dart';
import '../../app/theme.dart';
import '../../core/errors.dart';
import '../../core/widgets.dart';

enum _Mode { signIn, signUp, reset }

/// E-posta ile kayıt, giriş ve şifre sıfırlama.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.next});
  final String? next;
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  late _Mode _mode = widget.next == null ? _Mode.signIn : _Mode.signUp;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  String? _info;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  GoTrueClient get _auth => Supabase.instance.client.auth;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _info = null);
    final email = _email.text.trim();
    try {
      switch (_mode) {
        case _Mode.signIn:
          await _auth.signInWithPassword(email: email, password: _password.text);
          if (mounted) context.go(widget.next ?? '/home');
        case _Mode.signUp:
          final res = await _auth.signUp(
            email: email,
            password: _password.text,
            data: {'display_name': _name.text.trim()},
            emailRedirectTo: AppConfig.authRedirect,
          );
          if (res.session == null) {
            setState(() {
              _info = 'Doğrulama bağlantısını $email adresine gönderdik. Bağlantıya dokunduktan sonra giriş yapabilirsin.';
              _mode = _Mode.signIn;
            });
          } else if (mounted) {
            context.go(widget.next ?? '/home');
          }
        case _Mode.reset:
          await _auth.resetPasswordForEmail(email, redirectTo: AppConfig.authRedirect);
          setState(() {
            _info = 'Bu adrese kayıtlı bir hesap varsa şifre sıfırlama bağlantısı gönderildi.';
            _mode = _Mode.signIn;
          });
      }
    } catch (e) {
      if (mounted) showError(context, AppError.from(e));
    }
  }

  Future<void> _resend() async {
    try {
      await _auth.resend(type: OtpType.signup, email: _email.text.trim(), emailRedirectTo: AppConfig.authRedirect);
      if (mounted) showSnack(context, 'Doğrulama e-postası yeniden gönderildi.');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_mode) { _Mode.signIn => 'Giriş yap', _Mode.signUp => 'Hesap oluştur', _Mode.reset => 'Şifreni sıfırla' };
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 32),
            children: [
              Text(title, style: context.t.headlineMedium),
              const SizedBox(height: 8),
              Text(
                _mode == _Mode.signUp ? 'Yuvanı oluşturmak ya da bir yuvaya katılmak için önce hesabını aç.' : 'EmuYuva hesabınla devam et.',
                style: context.t.bodyMedium?.copyWith(color: context.c.muted),
              ),
              if (_info != null) ...[
                const SizedBox(height: 16),
                Panel(child: Row(children: [Icon(Icons.mark_email_read_outlined, color: context.c.label), const SizedBox(width: 12), Expanded(child: Text(_info!))])),
              ],
              const SizedBox(height: 24),
              if (_mode == _Mode.signUp) ...[
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Adın'),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Adını yaz' : null,
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: _mode == _Mode.reset ? TextInputAction.done : TextInputAction.next,
                decoration: const InputDecoration(labelText: 'E-posta'),
                validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Geçerli bir e-posta yaz',
              ),
              if (_mode != _Mode.reset) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  autofillHints: [_mode == _Mode.signUp ? AutofillHints.newPassword : AutofillHints.password],
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Şifre',
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Şifreyi göster' : 'Şifreyi gizle',
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) => (v ?? '').length < 8 ? 'En az 8 karakter' : null,
                ),
              ],
              const SizedBox(height: 24),
              BusyButton(label: title, onPressed: _submit),
              const SizedBox(height: 8),
              if (_mode == _Mode.signIn) ...[
                TextButton(onPressed: () => setState(() => _mode = _Mode.reset), child: const Text('Şifremi unuttum')),
                TextButton(onPressed: () => setState(() => _mode = _Mode.signUp), child: const Text('Hesabın yok mu? Kayıt ol')),
                if (_info != null) TextButton(onPressed: _resend, child: const Text('Doğrulama e-postasını yeniden gönder')),
              ] else
                TextButton(onPressed: () => setState(() => _mode = _Mode.signIn), child: const Text('Giriş ekranına dön')),
              const SizedBox(height: 16),
              Text.rich(
                TextSpan(text: 'Devam ederek ', children: [
                  WidgetSpan(child: GestureDetector(onTap: () => context.push('/legal/terms'), child: Text('Kullanım Koşulları', style: TextStyle(color: context.c.label, decoration: TextDecoration.underline)))),
                  const TextSpan(text: ' ve '),
                  WidgetSpan(child: GestureDetector(onTap: () => context.push('/legal/privacy'), child: Text('Gizlilik Metni', style: TextStyle(color: context.c.label, decoration: TextDecoration.underline)))),
                  const TextSpan(text: '\'ni kabul etmiş olursun.'),
                ]),
                style: context.t.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
