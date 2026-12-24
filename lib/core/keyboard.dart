import 'package:material_ui/material_ui.dart';

/// Boş bir yere dokununca ya da sayfa dikey kaydırılınca klavyeyi kapatır.
/// Uygulamanın en dışında durur; bütün sayfalarda ve alt pencerelerde geçerlidir.
class KeyboardDismisser extends StatelessWidget {
  const KeyboardDismisser({super.key, required this.child});
  final Widget child;

  static void _close() => FocusManager.instance.primaryFocus?.unfocus();

  bool _onScroll(ScrollStartNotification n) {
    // Yalnız parmakla kaydırma; alan odaklanınca kendiliğinden olan kaydırma sayılmaz.
    final byFinger = n.dragDetails != null && n.metrics.axis == Axis.vertical;
    final insideField = n.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    if (byFinger && !insideField) _close();
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollStartNotification>(
        onNotification: _onScroll,
        child: GestureDetector(behavior: HitTestBehavior.translucent, excludeFromSemantics: true, onTap: _close, child: child),
      );
}
