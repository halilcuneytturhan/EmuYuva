import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme.dart';
import '../../core/widgets.dart';

/// Şifre sıfırlama bağlantısından dönünce yeni şifre belirlenir.
class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});
  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();

  @override
  void dispose() {
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    try {
      await Supabase.instance.client.auth.updateUser(UserAttributes(password: _pw.text));
      if (!mounted) return;
      showSnack(context, 'Şifren güncellendi');
      context.go('/home');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Yeni şifre')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(kSide), children: [
            Text('Hesabın için yeni bir şifre belirle.', style: context.t.bodyMedium),
            const SizedBox(height: 16),
            TextFormField(controller: _pw, obscureText: true, autofocus: true, autofillHints: const [AutofillHints.newPassword], decoration: const InputDecoration(labelText: 'Yeni şifre'), validator: (v) => (v ?? '').length < 8 ? 'En az 8 karakter' : null),
            const SizedBox(height: 12),
            TextFormField(controller: _pw2, obscureText: true, decoration: const InputDecoration(labelText: 'Yeni şifre (tekrar)'), validator: (v) => v != _pw.text ? 'Şifreler aynı değil' : null),
            const SizedBox(height: 24),
            BusyButton(label: 'Kaydet', onPressed: _save),
          ]),
        ),
      );
}
