import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// "Devam ederek…" yasal bilgilendirmesi; hesap açılan her ekranda gösterilir.
class LegalNotice extends StatelessWidget {
  const LegalNotice({super.key});

  @override
  Widget build(BuildContext context) {
    WidgetSpan link(String text, String doc) => WidgetSpan(
          child: GestureDetector(
            onTap: () => context.push('/legal/$doc'),
            child: Text(text, style: TextStyle(color: context.c.label, decoration: TextDecoration.underline)),
          ),
        );
    return Text.rich(
      TextSpan(text: 'Devam ederek ', children: [
        link('Kullanım Koşulları', 'terms'),
        const TextSpan(text: ' ve '),
        link('Gizlilik Metni', 'privacy'),
        const TextSpan(text: '\'ni kabul etmiş olursun.'),
      ]),
      style: context.t.bodySmall,
      textAlign: TextAlign.center,
    );
  }
}
