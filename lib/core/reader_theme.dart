import 'package:material_ui/material_ui.dart';

const paper = Color(0xFFFBF5DD);
const surface = Color(0xFFE7E1B1);
const accent = Color(0xFF306D29);
const ink = Color(0xFF0D530E);
const mutedInk = Color(0xFF4A5D46);

ThemeData readerTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: accent).copyWith(
    primary: accent,
    onPrimary: paper,
    primaryContainer: accent,
    onPrimaryContainer: paper,
    secondaryContainer: surface,
    onSecondaryContainer: ink,
    surface: paper,
    onSurface: ink,
    onSurfaceVariant: mutedInk,
  );
  final theme = ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: paper,
    appBarTheme: const AppBarTheme(backgroundColor: paper, foregroundColor: ink),
    inputDecorationTheme: const InputDecorationThemeData(
      filled: true,
      fillColor: surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: accent,
    ),
    dividerColor: surface,
  );
  return theme.copyWith(
    textTheme: theme.textTheme.apply(bodyColor: ink, displayColor: ink),
    navigationBarTheme: theme.navigationBarTheme.copyWith(
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? paper : ink,
        ),
      ),
    ),
  );
}
