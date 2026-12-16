import 'package:flutter/material.dart';

const background = Color(0xff101116);
const surface = Color(0xff191b24);
const line = Color(0xff292c39);
const muted = Color(0xffa8adbd);
const accent = Color(0xffb5b6ff);
const ink = Color(0xfff2f2f8);

ThemeData filesTheme() {
  final scheme = const ColorScheme.dark(
    primary: accent,
    onPrimary: Color(0xff1b1a39),
    surface: surface,
    onSurface: ink,
    onSurfaceVariant: muted,
    outline: line,
    outlineVariant: line,
    error: Color(0xffffb3ac),
  );
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: color),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: ink,
    ),
    dividerColor: line,
    textTheme: const TextTheme(
      displaySmall: TextStyle(fontSize: 41, height: 1.05, fontWeight: FontWeight.w800, letterSpacing: -1.8),
      headlineMedium: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1.15),
      titleLarge: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.35),
      bodyMedium: TextStyle(fontSize: 14, height: 1.35),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      hintStyle: const TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: border(line),
      enabledBorder: border(line),
      focusedBorder: border(accent),
      errorBorder: border(scheme.error),
      focusedErrorBorder: border(scheme.error),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class MessagePanel extends StatelessWidget {
  const MessagePanel({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 340),
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: accent, size: 37),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(detail!, textAlign: TextAlign.center, style: const TextStyle(color: muted)),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    ),
  );
}
