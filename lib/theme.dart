// Ecom Audit visual theme — dark navy + bright blue, matching Ali's mockup.
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

class AppColors {
  static const navy = Color(0xFF0A1B33);
  static const navyDeep = Color(0xFF071224);
  static const navyCard = Color(0xFF12294D);
  static const primary = Color(0xFF1E6BFF);
  static const primaryLight = Color(0xFF4D8DFF);
  static const accent = Color(0xFF2E7DFF);
  static const bgLight = Color(0xFFF2F5F9);
  static const success = Color(0xFF1E9E5A);
  static const danger = Color(0xFFE5484D);
  static const warning = Color(0xFFF5A623);
  static const cardText = Color(0xFF101828);
  static const cardMuted = Color(0xFF667085);
}

String money(double v, [String currency = 'PKR']) {
  final fmt = NumberFormat('#,##0', 'en_US');
  final sign = v < 0 ? '-' : '';
  return '$currency $sign${fmt.format(v.abs())}';
}

ThemeData buildTheme({required bool dark}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: AppColors.primary,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? AppColors.navy : AppColors.bgLight,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? AppColors.navy : Colors.white,
      foregroundColor: dark ? Colors.white : AppColors.cardText,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: dark ? Colors.white : AppColors.cardText,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: EdgeInsets.zero,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: AppColors.primary),
        foregroundColor: AppColors.primary,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF0F2440) : const Color(0xFFF8FAFC),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: dark ? AppColors.navyDeep : Colors.white,
      selectedItemColor: AppColors.primaryLight,
      unselectedItemColor: dark ? Colors.white60 : Colors.grey,
      type: BottomNavigationBarType.fixed,
      showUnselectedLabels: true,
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: dark ? AppColors.navy : Colors.white,
    ),
  );
}
