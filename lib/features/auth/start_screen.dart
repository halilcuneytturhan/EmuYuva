import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/errors.dart';
import '../../core/widgets.dart';
import 'account.dart';
import 'legal_notice.dart';

/// Hesapsız başla: yalnız ad sorulur, yuva "Bizim Ev" adıyla hemen açılır.
class StartScreen extends ConsumerStatefulWidget {
  const StartScreen({super.key});
  @override
  ConsumerState<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends ConsumerState<StartScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<String> _timezone() async {
    try {
      return (await FlutterTimezone.getLocalTimezone().timeout(const Duration(seconds: 2))).identifier;
    } catch (_) {
      return 'Europe/Istanbul';
    }
  }

  Future<void> _start() async {
    if (_busy || !_form.currentState!.validate()) return;
    _busy = true;
    try {
      await ensureSession(ref, _name.text.trim());
      try {
        final id = await ref.read(repoProvider).createHousehold('Bizim Ev', await _timezone());
        await ref.read(activeHouseholdIdProvider.notifier).select(id);
      } catch (e) {
        // Önceki denemede yuva açılmış ama yanıt gelmemiş olabilir.
        if (AppError.from(e).code != 'limit_households') rethrow;
      }
      ref.invalidate(householdsProvider);
      try {
        await ref.read(householdsProvider.future);
      } catch (_) {}
      if (mounted) context.go('/home');
    } on GuestDisabled {
      if (mounted) context.push('/auth?next=/create');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide), children: [
              Text('Adın ne?', style: context.t.headlineMedium),
              const SizedBox(height: 8),
              Text('Ailen seni bu adla görecek. E-posta ya da şifre gerekmez.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
              const SizedBox(height: 24),
              TextFormField(
                controller: _name,
                autofocus: true,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(labelText: 'Adın', counterText: ''),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Adını yaz' : null,
              ),
              const SizedBox(height: 20),
              BusyButton(label: 'Yuvamı aç', onPressed: _start),
              const SizedBox(height: 16),
              const LegalNotice(),
            ]),
          ),
        ),
      );
}
