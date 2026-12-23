import 'package:material_ui/material_ui.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// Apple'ın kurallarına uygun düğme (metin yalnız "ile devam et" kalıbında olabilir).
/// İşlem sürerken ikinci dokunuşu yok sayar.
class AppleButton extends StatefulWidget {
  const AppleButton({super.key, required this.onPressed});
  final Future<void> Function() onPressed;
  @override
  State<AppleButton> createState() => _AppleButtonState();
}

class _AppleButtonState extends State<AppleButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _busy
      ? const SizedBox(height: 52, child: Center(child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.4))))
      // Düğmenin yüksekliği sabit; büyük yazı ayarında metin taşmasın.
      : MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: SignInWithAppleButton(
            text: 'Apple ile devam et',
            height: 52,
            borderRadius: BorderRadius.circular(26),
            style: Theme.of(context).brightness == Brightness.dark ? SignInWithAppleButtonStyle.white : SignInWithAppleButtonStyle.black,
            onPressed: _run,
          ),
        );
}

const appleOnlyOnIphone = 'Apple ile devam et şu an yalnız iPhone\'da var.';
