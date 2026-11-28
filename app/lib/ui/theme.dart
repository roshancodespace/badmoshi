import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

class ExpressiveSeedPreset {
  final String name;
  final int colorValue;
  final Color swatchDark;
  final Color swatchLight;
  final Color darkPrimary;
  final Color darkOnPrimary;
  final Color darkContainer;
  final Color darkOnContainer;
  final Color lightPrimary;
  final Color lightContainer;
  final Color lightOnContainer;

  const ExpressiveSeedPreset({
    required this.name,
    required this.colorValue,
    required this.swatchDark,
    required this.swatchLight,
    required this.darkPrimary,
    required this.darkOnPrimary,
    required this.darkContainer,
    required this.darkOnContainer,
    required this.lightPrimary,
    required this.lightContainer,
    required this.lightOnContainer,
  });
}

const List<ExpressiveSeedPreset> expressiveSeeds = [
  ExpressiveSeedPreset(
    name: 'Ice Blue',
    colorValue: 0xFF5B449C,
    swatchDark: Color(0xFF89D4FF),
    swatchLight: Color(0xFF1D3549),
    darkPrimary: Color(0xFF89D4FF),
    darkOnPrimary: Color(0xFF0A2738),
    darkContainer: Color(0xFF1D3549),
    darkOnContainer: Color(0xFFD9EFFF),
    lightPrimary: Color(0xFF0F6B99),
    lightContainer: Color(0xFFDDF1FC),
    lightOnContainer: Color(0xFF0A2738),
  ),
  ExpressiveSeedPreset(
    name: 'Violet',
    colorValue: 0xFF8B5CF6,
    swatchDark: Color(0xFFC4B5FD),
    swatchLight: Color(0xFF2E2252),
    darkPrimary: Color(0xFFC4B5FD),
    darkOnPrimary: Color(0xFF21134A),
    darkContainer: Color(0xFF2E2252),
    darkOnContainer: Color(0xFFEDE8FF),
    lightPrimary: Color(0xFF5B449C),
    lightContainer: Color(0xFFEAE2FA),
    lightOnContainer: Color(0xFF1D133B),
  ),
  ExpressiveSeedPreset(
    name: 'Emerald',
    colorValue: 0xFF10B981,
    swatchDark: Color(0xFF5EEAD4),
    swatchLight: Color(0xFF14382F),
    darkPrimary: Color(0xFF5AE4A7),
    darkOnPrimary: Color(0xFF05291A),
    darkContainer: Color(0xFF133B2C),
    darkOnContainer: Color(0xFFCFFAEA),
    lightPrimary: Color(0xFF0E7C53),
    lightContainer: Color(0xFFD7F5E8),
    lightOnContainer: Color(0xFF07291C),
  ),
  ExpressiveSeedPreset(
    name: 'Coral',
    colorValue: 0xFFF97360,
    swatchDark: Color(0xFFFF9E8E),
    swatchLight: Color(0xFF47211C),
    darkPrimary: Color(0xFFFF9E8E),
    darkOnPrimary: Color(0xFF3E110A),
    darkContainer: Color(0xFF4A221C),
    darkOnContainer: Color(0xFFFFE2DD),
    lightPrimary: Color(0xFFC94432),
    lightContainer: Color(0xFFFCE0DC),
    lightOnContainer: Color(0xFF3E110A),
  ),
  ExpressiveSeedPreset(
    name: 'Amber',
    colorValue: 0xFFF59E0B,
    swatchDark: Color(0xFFFFCF66),
    swatchLight: Color(0xFF433112),
    darkPrimary: Color(0xFFFFCF66),
    darkOnPrimary: Color(0xFF332100),
    darkContainer: Color(0xFF453312),
    darkOnContainer: Color(0xFFFFF0C7),
    lightPrimary: Color(0xFFB36800),
    lightContainer: Color(0xFFFBECD0),
    lightOnContainer: Color(0xFF332000),
  ),
  ExpressiveSeedPreset(
    name: 'Sakura',
    colorValue: 0xFFEC4899,
    swatchDark: Color(0xFFF9A8D4),
    swatchLight: Color(0xFF461D35),
    darkPrimary: Color(0xFFF9A8D4),
    darkOnPrimary: Color(0xFF3D0E29),
    darkContainer: Color(0xFF471E37),
    darkOnContainer: Color(0xFFFFE3F2),
    lightPrimary: Color(0xFFBC2672),
    lightContainer: Color(0xFFFCE0EE),
    lightOnContainer: Color(0xFF3D0E29),
  ),
  ExpressiveSeedPreset(
    name: 'Cobalt',
    colorValue: 0xFF3B82F6,
    swatchDark: Color(0xFF7CB4FF),
    swatchLight: Color(0xFF1A2F4F),
    darkPrimary: Color(0xFF7CB4FF),
    darkOnPrimary: Color(0xFF0A2142),
    darkContainer: Color(0xFF1B3152),
    darkOnContainer: Color(0xFFDCEBFF),
    lightPrimary: Color(0xFF1D5FD6),
    lightContainer: Color(0xFFDCE8FC),
    lightOnContainer: Color(0xFF0A2142),
  ),
  ExpressiveSeedPreset(
    name: 'Mono',
    colorValue: 0xFFCBD5E1,
    swatchDark: Color(0xFFF1F5F9),
    swatchLight: Color(0xFF282E38),
    darkPrimary: Color(0xFFF1F5F9),
    darkOnPrimary: Color(0xFF0E1218),
    darkContainer: Color(0xFF2B313C),
    darkOnContainer: Color(0xFFF1F5F9),
    lightPrimary: Color(0xFF1F242D),
    lightContainer: Color(0xFFE6E9EF),
    lightOnContainer: Color(0xFF12151B),
  ),
];

ColorScheme _buildScheme({
  required bool dark,
  required bool amoled,
  required int seedColorValue,
}) {
  final preset = expressiveSeeds.cast<ExpressiveSeedPreset?>().firstWhere(
        (p) => p?.colorValue == seedColorValue,
        orElse: () => null,
      );

  if (preset != null) {
    return dark
        ? ColorScheme.dark(
            primary: preset.darkPrimary,
            onPrimary: preset.darkOnPrimary,
            primaryContainer: preset.darkContainer,
            onPrimaryContainer: preset.darkOnContainer,
            secondary: const Color(0xFFA7B4D0),
            onSecondary: const Color(0xFF161E2E),
            secondaryContainer:
                amoled ? const Color(0xFF161A22) : const Color(0xFF282F3E),
            onSecondaryContainer: const Color(0xFFE6ECF7),
            surface: amoled ? Colors.black : const Color(0xFF0D1016),
            surfaceContainerLowest:
                amoled ? Colors.black : const Color(0xFF080A0E),
            surfaceContainerLow:
                amoled ? const Color(0xFF090B0E) : const Color(0xFF151922),
            surfaceContainer:
                amoled ? const Color(0xFF101318) : const Color(0xFF1A1F2A),
            surfaceContainerHigh:
                amoled ? const Color(0xFF161A21) : const Color(0xFF202633),
            surfaceContainerHighest:
                amoled ? const Color(0xFF1D222B) : const Color(0xFF262C3A),
            onSurface: const Color(0xFFEEF2F8),
            onSurfaceVariant: const Color(0xFF9BA4B5),
            outline: const Color(0xFF3A4254),
            outlineVariant:
                amoled ? const Color(0xFF1A1F28) : const Color(0xFF272E3D),
          )
        : ColorScheme.light(
            primary: preset.lightPrimary,
            onPrimary: Colors.white,
            primaryContainer: preset.lightContainer,
            onPrimaryContainer: preset.lightOnContainer,
            secondary: const Color(0xFF5D6270),
            onSecondary: Colors.white,
            secondaryContainer: const Color(0xFFEAECEF),
            onSecondaryContainer: const Color(0xFF1D2026),
            surface: const Color(0xFFFAFAFC),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: const Color(0xFFF2F3F7),
            surfaceContainer: const Color(0xFFECEEF3),
            surfaceContainerHigh: const Color(0xFFE5E8EE),
            surfaceContainerHighest: const Color(0xFFDDE1E9),
            onSurface: const Color(0xFF17191F),
            onSurfaceVariant: const Color(0xFF5E6472),
            outline: const Color(0xFFC2C7D4),
            outlineVariant: const Color(0xFFDCE0E9),
          );
  }

  return ColorScheme.fromSeed(
    seedColor: Color(seedColorValue),
    brightness: dark ? Brightness.dark : Brightness.light,
  );
}

ThemeData buildAppTheme({
  required bool dark,
  bool amoled = false,
  int seedColorValue = 0xFF5B449C,
}) {
  final brightness = dark ? Brightness.dark : Brightness.light;
  final cs = _buildScheme(
    dark: dark,
    amoled: amoled,
    seedColorValue: seedColorValue,
  );

  final baseText = GoogleFonts.montserratTextTheme(
    ThemeData(brightness: brightness, useMaterial3: true).textTheme,
  );
  final textTheme = baseText.copyWith(
    headlineMedium: baseText.headlineMedium?.copyWith(
      fontSize: 27,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.6,
      color: cs.onSurface,
    ),
    titleLarge: baseText.titleLarge?.copyWith(
      fontSize: 18.5,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.25,
      color: cs.onSurface,
    ),
    titleMedium: baseText.titleMedium?.copyWith(
      fontSize: 15.5,
      fontWeight: FontWeight.w600,
      color: cs.onSurface,
    ),
    bodyMedium: baseText.bodyMedium?.copyWith(
      fontSize: 14,
      color: cs.onSurface,
    ),
    bodySmall: baseText.bodySmall?.copyWith(
      fontSize: 12,
      color: cs.onSurfaceVariant,
    ),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: cs,
    fontFamily: GoogleFonts.montserrat().fontFamily,
    textTheme: textTheme,
    scaffoldBackgroundColor: cs.surface,
    cardTheme: CardThemeData(
      color: cs.surfaceContainerLow,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark
          ? (amoled ? Colors.black : const Color(0xFF151922))
          : const Color(0xFFF4F5F8),
      surfaceTintColor: Colors.transparent,
      indicatorColor: cs.primaryContainer,
      elevation: 0,
      height: 72,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return GoogleFonts.montserrat(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? cs.onSurface : cs.onSurfaceVariant,
        );
      }),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: cs.outline.withValues(alpha: 0.45)),
      selectedColor: cs.primaryContainer,
      backgroundColor: Colors.transparent,
      labelStyle: GoogleFonts.montserrat(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: cs.onSurface,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: cs.surfaceContainerLow,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: cs.surfaceContainerLow,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cs.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: cs.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: cs.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: cs.primary, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        animationDuration: const Duration(milliseconds: 170),
        shape: WidgetStateProperty.resolveWith((states) {
          final pressed = states.contains(WidgetState.pressed);
          return pressed
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
              : const StadiumBorder();
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        animationDuration: const Duration(milliseconds: 170),
        shape: WidgetStateProperty.resolveWith((states) {
          final pressed = states.contains(WidgetState.pressed);
          return pressed
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
              : const StadiumBorder();
        }),
      ),
    ),
  );
}
