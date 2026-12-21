import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/widgets.dart';
import 'account.dart';

/// Hesapsız başlayan kişi yuvasını kalıcı yapar: e-posta → doğrula → şifre.
class SaveAccountScreen extends ConsumerStatefulWidget {
  const SaveAccountScreen({super.key});
  @override
  ConsumerState<SaveAccountScreen> createState() => _SaveAccountScreenState();
}

class _SaveAccountScreenState extends ConsumerState<SaveAccountScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _editEmail = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    await _guard(() async {
      await ref.read(accountServiceProvider).addEmail(_email.text.trim());
      if (mounted) setState(() => _editEmail = false);
    });
  }

  Future<void> _check() => _guard(() async {
        await ref.read(accountServiceProvider).refresh();
        if (mounted && (ref.read(accountProvider)?.guest ?? false)) showSnack(context, 'Henüz doğrulanmadı. E-postandaki bağlantıya dokun.');
      });

  Future<void> _savePassword() async {
    if (!_form.currentState!.validate()) return;
    await _guard(() async {
      await ref.read(accountServiceProvider).setPassword(_password.text);
      if (!mounted) return;
      showSnack(context, 'Hesabın kaydedildi. Artık her telefondan girebilirsin.');
      context.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(accountProvider);
    List<Widget> page(String title, String body, List<Widget> children) => [
          Text(title, style: context.t.headlineMedium),
          const SizedBox(height: 8),
          Text(body, style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
          const SizedBox(height: 24),
          ...children,
        ];

    final children = switch (a) {
      null => page('Giriş yapılmamış', 'Hesabını kaydetmek için önce yuvanı aç.', const []),
      (guest: true, needsPassword: _, email: _, pendingEmail: final String pending) when !_editEmail => page(
          'E-postanı aç',
          '$pending adresine bir bağlantı gönderdik. Dokun, sonra buraya dön.',
          [
            BusyButton(label: 'Dokundum, devam et', onPressed: _check),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => setState(() {
                _email.text = pending;
                _editEmail = true;
              }),
              child: const Text('E-posta gelmedi ya da adres yanlış'),
            ),
          ]),
      (guest: true, needsPassword: _, email: _, pendingEmail: _) => page('Yuvanı kaydet', 'Telefonun değişirse yuvan kaybolmasın. E-postanı yaz, bağlantı gönderelim.', [
          TextFormField(
            key: const ValueKey('email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'E-posta'),
            validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Geçerli bir e-posta yaz',
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Bağlantı gönder', onPressed: _send),
        ]),
      (guest: _, needsPassword: true, email: _, pendingEmail: _) => page('Son adım: şifre', 'E-postan doğrulandı. Başka telefondan girebilmek için bir şifre belirle.', [
          TextFormField(
            key: const ValueKey('password'),
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'Şifre', helperText: 'En az 8 karakter'),
            validator: (v) => (v ?? '').length < 8 ? 'En az 8 karakter' : null,
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Kaydet', onPressed: _savePassword),
        ]),
      _ => page('Hesabın kayıtlı', a.email ?? '', const []),
    };
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(child: Form(key: _form, child: ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide), children: children))),
    );
  }
}
