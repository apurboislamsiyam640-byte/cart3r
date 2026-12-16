import 'package:flutter/material.dart';
import '../services/local_store.dart';

/// One selectable app-wide design ("theme"). The app ships with seven of
/// these built in; the owner picks the active one in the Admin Panel and
/// the choice reaches every phone through GET /settings (`appTheme`) —
/// no app update needed to switch between the seven.
///
/// Only the identity colors vary per theme: background, card surface,
/// accents and the two big gradients. Text stays white/white70 everywhere
/// and the semantic colors (success green, danger red, warning orange)
/// are shared by all themes.
class AppPalette {
  final String id;
  final String nameBn;
  final String nameEn;

  /// Scaffold background base (AppColors.navy).
  final Color bgBase;

  /// Darkest background stop (AppColors.navyDeep).
  final Color bgDeep;

  /// Top stop of the full-screen background gradient.
  final Color bgTop;

  /// Card / sheet surface (AppColors.navyCard).
  final Color cardSurface;

  /// Bottom navigation bar background.
  final Color navBackground;

  /// Primary accent (AppColors.electricBlue): links, icons, focus rings.
  final Color accent;

  /// Secondary brand blue (AppColors.blue): glows, secondary gradient stop.
  final Color blue;

  /// Brand purple (AppColors.purple): shadows, mid gradient stop.
  final Color purple;

  /// Bright accent (AppColors.purpleBright): glows, highlights.
  final Color accent2;

  /// Main button / brand gradient stops (left → right).
  final List<Color> primaryGradientColors;

  /// Big card gradient stops (top-left → bottom-right).
  final List<Color> balanceGradientColors;

  const AppPalette({
    required this.id,
    required this.nameBn,
    required this.nameEn,
    required this.bgBase,
    required this.bgDeep,
    required this.bgTop,
    required this.cardSurface,
    required this.navBackground,
    required this.accent,
    required this.blue,
    required this.purple,
    required this.accent2,
    required this.primaryGradientColors,
    required this.balanceGradientColors,
  });

  LinearGradient get primaryGradient => LinearGradient(
        colors: primaryGradientColors,
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      );

  LinearGradient get balanceGradient => LinearGradient(
        colors: balanceGradientColors,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  LinearGradient get backgroundGradient => LinearGradient(
        colors: [bgTop, bgBase, bgDeep],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      );
}

/// The seven built-in designs. `midnight_neon` is the original CART3R
/// identity (dark navy + electric blue → violet → purple neon) and the
/// default; the values below reproduce it exactly.
class AppPalettes {
  AppPalettes._();

  static const String defaultId = 'midnight_neon';

  static const AppPalette midnightNeon = AppPalette(
    id: 'midnight_neon',
    nameBn: 'মিডনাইট নিয়ন',
    nameEn: 'Midnight Neon',
    bgBase: Color(0xFF050A1F),
    bgDeep: Color(0xFF03061A),
    bgTop: Color(0xFF081238),
    cardSurface: Color(0xFF0D1533),
    navBackground: Color(0xFF0A1130),
    accent: Color(0xFF00B4FF),
    blue: Color(0xFF2563EB),
    purple: Color(0xFF8B5CF6),
    accent2: Color(0xFFB537F2),
    primaryGradientColors: [
      Color(0xFF00B4FF),
      Color(0xFF8B5CF6),
      Color(0xFFB537F2),
    ],
    balanceGradientColors: [
      Color(0xFF1D4ED8),
      Color(0xFF6D28D9),
      Color(0xFF9333EA),
    ],
  );

  static const AppPalette royalGold = AppPalette(
    id: 'royal_gold',
    nameBn: 'রয়েল গোল্ড',
    nameEn: 'Royal Gold',
    bgBase: Color(0xFF0B0906),
    bgDeep: Color(0xFF050403),
    bgTop: Color(0xFF1A1206),
    cardSurface: Color(0xFF1A1409),
    navBackground: Color(0xFF100C05),
    accent: Color(0xFFFBBF24),
    blue: Color(0xFFB45309),
    purple: Color(0xFFF59E0B),
    accent2: Color(0xFFFCD34D),
    primaryGradientColors: [
      Color(0xFFD97706),
      Color(0xFFF59E0B),
      Color(0xFFFACC15),
    ],
    balanceGradientColors: [
      Color(0xFF92400E),
      Color(0xFFD97706),
      Color(0xFFF59E0B),
    ],
  );

  static const AppPalette emerald = AppPalette(
    id: 'emerald',
    nameBn: 'এমারাল্ড',
    nameEn: 'Emerald',
    bgBase: Color(0xFF04120C),
    bgDeep: Color(0xFF020805),
    bgTop: Color(0xFF07271A),
    cardSurface: Color(0xFF0A2016),
    navBackground: Color(0xFF06170F),
    accent: Color(0xFF34D399),
    blue: Color(0xFF059669),
    purple: Color(0xFF10B981),
    accent2: Color(0xFF6EE7B7),
    primaryGradientColors: [
      Color(0xFF059669),
      Color(0xFF10B981),
      Color(0xFF2DD4BF),
    ],
    balanceGradientColors: [
      Color(0xFF065F46),
      Color(0xFF059669),
      Color(0xFF34D399),
    ],
  );

  static const AppPalette sunsetRed = AppPalette(
    id: 'sunset_red',
    nameBn: 'সানসেট রেড',
    nameEn: 'Sunset Red',
    bgBase: Color(0xFF120507),
    bgDeep: Color(0xFF070203),
    bgTop: Color(0xFF26090D),
    cardSurface: Color(0xFF20090D),
    navBackground: Color(0xFF160507),
    accent: Color(0xFFFF5A5A),
    blue: Color(0xFFDC2626),
    purple: Color(0xFFEA580C),
    accent2: Color(0xFFF97316),
    primaryGradientColors: [
      Color(0xFFDC2626),
      Color(0xFFEF4444),
      Color(0xFFF97316),
    ],
    balanceGradientColors: [
      Color(0xFF7F1D1D),
      Color(0xFFDC2626),
      Color(0xFFEA580C),
    ],
  );

  static const AppPalette pinkCandy = AppPalette(
    id: 'pink_candy',
    nameBn: 'পিংক ক্যান্ডি',
    nameEn: 'Pink Candy',
    bgBase: Color(0xFF150A18),
    bgDeep: Color(0xFF0B0510),
    bgTop: Color(0xFF2A1230),
    cardSurface: Color(0xFF22102B),
    navBackground: Color(0xFF190B20),
    accent: Color(0xFFF9A8D4),
    blue: Color(0xFFEC4899),
    purple: Color(0xFFF472B6),
    accent2: Color(0xFFFBCFE8),
    primaryGradientColors: [
      Color(0xFFEC4899),
      Color(0xFFF9A8D4),
      Color(0xFFFCE7F3),
    ],
    balanceGradientColors: [
      Color(0xFF9D174D),
      Color(0xFFEC4899),
      Color(0xFFF9A8D4),
    ],
  );

  static const AppPalette oceanCyan = AppPalette(
    id: 'ocean_cyan',
    nameBn: 'ওশান সায়ান',
    nameEn: 'Ocean Cyan',
    bgBase: Color(0xFF03141A),
    bgDeep: Color(0xFF02090D),
    bgTop: Color(0xFF062630),
    cardSurface: Color(0xFF082730),
    navBackground: Color(0xFF051C24),
    accent: Color(0xFF22D3EE),
    blue: Color(0xFF0284C7),
    purple: Color(0xFF06B6D4),
    accent2: Color(0xFF2DD4BF),
    primaryGradientColors: [
      Color(0xFF0891B2),
      Color(0xFF22D3EE),
      Color(0xFF2DD4BF),
    ],
    balanceGradientColors: [
      Color(0xFF155E75),
      Color(0xFF0891B2),
      Color(0xFF22D3EE),
    ],
  );

  static const AppPalette violetRoyal = AppPalette(
    id: 'violet_royal',
    nameBn: 'ভায়োলেট রয়েল',
    nameEn: 'Violet Royal',
    bgBase: Color(0xFF0E0518),
    bgDeep: Color(0xFF07030F),
    bgTop: Color(0xFF1E0A38),
    cardSurface: Color(0xFF1A0B30),
    navBackground: Color(0xFF130722),
    accent: Color(0xFFC084FC),
    blue: Color(0xFF7C3AED),
    purple: Color(0xFFA855F7),
    accent2: Color(0xFFE879F9),
    primaryGradientColors: [
      Color(0xFF7C3AED),
      Color(0xFFC026D3),
      Color(0xFFE879F9),
    ],
    balanceGradientColors: [
      Color(0xFF4C1D95),
      Color(0xFF7C3AED),
      Color(0xFFD946EF),
    ],
  );

  static const List<AppPalette> all = [
    midnightNeon,
    royalGold,
    emerald,
    sunsetRed,
    pinkCandy,
    oceanCyan,
    violetRoyal,
  ];

  static bool isValid(String? id) => all.any((p) => p.id == id);

  static AppPalette byId(String? id) =>
      all.firstWhere((p) => p.id == id, orElse: () => midnightNeon);
}

/// Holds the active design for the whole app.
///
/// The server is the source of truth (the owner's Admin Panel choice,
/// delivered as `appTheme` in GET /settings and applied by
/// [ApiService.settings]); the last applied id is also kept on the device
/// (plain on-device storage, same pattern as LanguageController) so the
/// correct design shows instantly on the next launch, before the settings
/// fetch returns. Widgets read colors through [AppColors], which delegates
/// here, and the app root rebuilds on [notifyListeners] — so a change
/// re-skins every screen at once.
class ThemeController extends ChangeNotifier {
  ThemeController._() {
    _restore();
  }

  static final ThemeController instance = ThemeController._();

  static const _key = 'cart3r_app_theme';

  String _paletteId = AppPalettes.defaultId;

  String get paletteId => _paletteId;
  AppPalette get palette => AppPalettes.byId(_paletteId);

  Future<void> _restore() async {
    try {
      final saved = await LocalStore.get(_key);
      if (AppPalettes.isValid(saved) && saved != _paletteId) {
        _paletteId = saved!;
        notifyListeners();
      }
    } catch (_) {
      // Storage unavailable: keep the default design for this session.
    }
  }

  /// Switch the active design. Unknown ids are ignored; the choice is
  /// persisted so it survives restarts.
  void setTheme(String id) {
    if (!AppPalettes.isValid(id)) return;
    if (id != _paletteId) {
      _paletteId = id;
      notifyListeners();
    }
    _persist(id);
  }

  /// Apply the design id the server sent in GET /settings.
  void applyFromServer(String? id) {
    if (id != null) setTheme(id);
  }

  Future<void> _persist(String id) async {
    try {
      await LocalStore.set(_key, id);
    } catch (_) {
      // Non-fatal: the design still applies for this session.
    }
  }
}

/// CART3R visual identity, now theme-driven: the identity colors delegate
/// to the active [AppPalette] (see [ThemeController]) while the semantic
/// colors and text colors are shared by every design. Field names and
/// types are unchanged from the original static design, so existing
/// screens pick up the active palette without edits.
class AppColors {
  AppColors._();

  static AppPalette get _palette => ThemeController.instance.palette;

  static Color get navy => _palette.bgBase; // app background
  static Color get navyDeep => _palette.bgDeep;
  static Color get navyCard => _palette.cardSurface;
  static Color get navBackground => _palette.navBackground;
  static Color get electricBlue => _palette.accent;
  static Color get blue => _palette.blue;
  static const Color cyan = Color(0xFF22D3EE);
  static Color get purple => _palette.purple;
  static Color get purpleBright => _palette.accent2;
  static const Color green = Color(0xFF22C55E);
  static const Color orange = Color(0xFFF97316);
  static const Color pink = Color(0xFFEC4899);
  static const Color gold = Color(0xFFFFC93C);
  static const Color textPrimary = Color(0xFFF4F6FF);
  static const Color textMuted = Color(0xFF9AA6CF);
  static const Color danger = Color(0xFFEF4444);

  static LinearGradient get primaryGradient => _palette.primaryGradient;

  /// Blue → violet sweep used by the big balance / featured cards
  /// (theme equivalent in the other designs).
  static LinearGradient get balanceGradient => _palette.balanceGradient;

  /// Green → blue sweep used by positive actions (e.g. admin Approve).
  /// Shared by all themes (semantic colors do not change with the design).
  static const LinearGradient successGradient = LinearGradient(
    colors: [Color(0xFF16A34A), Color(0xFF0EA5E9)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static LinearGradient get backgroundGradient => _palette.backgroundGradient;
}

/// Fade + slight slide page transition (~the Material route duration),
/// used on Android instead of the default zoom/fade-through so screen
/// changes feel smooth and consistent with the in-app animations.
class FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.05, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

class AppTheme {
  AppTheme._();

  /// One consistent design system for EVERY screen (user + admin):
  /// readable text scale, 16px-radius inputs/buttons, glassy dialogs
  /// and sheets, themed switches/chips/dividers — so a screen that
  /// only uses stock Material widgets still matches the custom ones.
  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    final radius = BorderRadius.circular(16);
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: color, width: width),
        );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.navy,
      colorScheme: ColorScheme.dark(
        primary: AppColors.electricBlue,
        secondary: AppColors.purpleBright,
        surface: AppColors.navyCard,
        error: AppColors.danger,
        onPrimary: Colors.white,
        onSurface: AppColors.textPrimary,
      ),
      textTheme: base.textTheme
          .apply(
            bodyColor: AppColors.textPrimary,
            displayColor: AppColors.textPrimary,
          )
          .copyWith(
            headlineSmall: const TextStyle(
                fontSize: 22, fontWeight: FontWeight.w800, height: 1.25),
            titleLarge: const TextStyle(
                fontSize: 19, fontWeight: FontWeight.w800, height: 1.3),
            titleMedium: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, height: 1.35),
            titleSmall: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w700, height: 1.35),
            bodyLarge: const TextStyle(fontSize: 15.5, height: 1.45),
            bodyMedium: const TextStyle(fontSize: 14.5, height: 1.45),
            bodySmall: const TextStyle(
                fontSize: 12.5, height: 1.4, color: AppColors.textMuted),
            labelLarge:
                const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeSlidePageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 18.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
      iconTheme: const IconThemeData(color: AppColors.textPrimary, size: 22),
      dividerTheme: DividerThemeData(
        color: Colors.white.withOpacity(0.10),
        thickness: 1,
        space: 1,
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        titleTextStyle:
            TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.35),
        subtitleTextStyle:
            TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.4),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16))),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withOpacity(0.06),
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
        labelStyle: const TextStyle(color: AppColors.textMuted),
        helperStyle: const TextStyle(color: AppColors.textMuted, height: 1.4),
        errorStyle: const TextStyle(color: AppColors.danger, height: 1.4),
        prefixIconColor: AppColors.textMuted,
        suffixIconColor: AppColors.textMuted,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: inputBorder(Colors.white.withOpacity(0.12)),
        enabledBorder: inputBorder(Colors.white.withOpacity(0.12)),
        focusedBorder: inputBorder(AppColors.electricBlue, 1.6),
        errorBorder: inputBorder(AppColors.danger.withOpacity(0.7)),
        focusedErrorBorder: inputBorder(AppColors.danger, 1.6),
        disabledBorder: inputBorder(Colors.white.withOpacity(0.06)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.electricBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle:
              const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          side: BorderSide(color: Colors.white.withOpacity(0.28)),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.electricBlue,
          textStyle:
              const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white.withOpacity(0.07),
        selectedColor: AppColors.electricBlue.withOpacity(0.85),
        labelStyle: const TextStyle(fontWeight: FontWeight.w700),
        side: BorderSide(color: Colors.white.withOpacity(0.16)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? Colors.white
                : AppColors.textMuted),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? AppColors.electricBlue.withOpacity(0.75)
                : Colors.white.withOpacity(0.14)),
        trackOutlineColor:
            WidgetStateProperty.all(Colors.white.withOpacity(0.18)),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: AppColors.navyCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        titleTextStyle: const TextStyle(
            fontSize: 17.5, fontWeight: FontWeight.w800, height: 1.35),
        contentTextStyle: const TextStyle(fontSize: 14.5, height: 1.5),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.navyCard,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.navyCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.electricBlue,
        linearTrackColor: Colors.white.withOpacity(0.12),
        circularTrackColor: Colors.white.withOpacity(0.12),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.navyCard,
        contentTextStyle:
            const TextStyle(color: AppColors.textPrimary, height: 1.4),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: AppColors.navBackground,
        selectedItemColor: AppColors.electricBlue,
        unselectedItemColor: AppColors.textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 12,
      ),
    );
  }
}

/// Formats a taka amount the way the reference UI does: ৳ 1,250.00
String formatTaka(num amount) {
  final fixed = amount.toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  return '৳ $buf.${parts[1]}';
}
