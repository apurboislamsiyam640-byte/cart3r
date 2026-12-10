/// Ready-made launcher icons ("app icons").
///
/// The app ships with 22 built-in launcher icons: the current default
/// Crown+C icon, 11 designs the owner sent, and 10 designs made for him.
/// The owner picks the active one in the Admin Panel and the choice reaches
/// every phone through GET /settings (`appIcon`) — no app update needed to
/// switch between these 22.
///
/// How switching works on Android: each non-default icon has an
/// `activity-alias` in AndroidManifest.xml pointing at MainActivity with
/// that icon. Switching enables one component (the alias, or MainActivity
/// itself for `default`) and disables the others through a MethodChannel
/// call handled in MainActivity.kt (`cart3r/app_icon` → `setIcon`).
/// Android only allows icons that are bundled in the APK, so a brand-new
/// design still needs an app update — switching between these 22 does not.
///
/// Note: a phone launcher may crop/round the icon (circle or squircle
/// mask). The clean drawn icons read best at small size; the owner's
/// poster-style designs are busy by nature and lose their small text.
class AppIconOption {
  final String id;
  final String nameBn;
  final String nameEn;

  /// Flutter asset used for the preview in the Admin Panel.
  final String asset;

  /// Android activity-alias name (relative, e.g. `.Icon_u_worksmart`),
  /// or null for the default icon (MainActivity itself).
  final String? alias;

  const AppIconOption({
    required this.id,
    required this.nameBn,
    required this.nameEn,
    required this.asset,
    this.alias,
  });

  bool get isDefault => alias == null;
}

class AppIcons {
  AppIcons._();

  static const String defaultId = 'default';

  static const List<AppIconOption> all = [
    AppIconOption(
      id: 'default',
      nameBn: 'ডিফল্ট (Crown+C)',
      nameEn: 'Default (Crown+C)',
      asset: 'assets/icons/icon_default.png',
    ),
    // --- Owner's own designs (11) ---
    AppIconOption(
      id: 'u_worksmart',
      nameBn: 'ওয়ার্ক স্মার্ট',
      nameEn: 'Work Smart',
      asset: 'assets/icons/icon_u_worksmart.png',
      alias: '.Icon_u_worksmart',
    ),
    AppIconOption(
      id: 'u_socialpen',
      nameBn: 'সোশ্যাল পেন',
      nameEn: 'Social Pen',
      asset: 'assets/icons/icon_u_socialpen.png',
      alias: '.Icon_u_socialpen',
    ),
    AppIconOption(
      id: 'u_phonesocial',
      nameBn: 'ফোন সোশ্যাল',
      nameEn: 'Phone Social',
      asset: 'assets/icons/icon_u_phonesocial.png',
      alias: '.Icon_u_phonesocial',
    ),
    AppIconOption(
      id: 'u_goldend',
      nameBn: 'গোল্ডেন D',
      nameEn: 'Golden D',
      asset: 'assets/icons/icon_u_goldend.png',
      alias: '.Icon_u_goldend',
    ),
    AppIconOption(
      id: 'u_robotposter',
      nameBn: 'রোবট পোস্টার',
      nameEn: 'Robot Poster',
      asset: 'assets/icons/icon_u_robotposter.png',
      alias: '.Icon_u_robotposter',
    ),
    AppIconOption(
      id: 'u_premiumgold',
      nameBn: 'প্রিমিয়াম গোল্ড',
      nameEn: 'Premium Gold',
      asset: 'assets/icons/icon_u_premiumgold.png',
      alias: '.Icon_u_premiumgold',
    ),
    AppIconOption(
      id: 'u_bluepro',
      nameBn: 'ব্লু প্রো',
      nameEn: 'Blue Pro',
      asset: 'assets/icons/icon_u_bluepro.png',
      alias: '.Icon_u_bluepro',
    ),
    AppIconOption(
      id: 'u_varsitypro',
      nameBn: 'ভার্সিটি প্রো',
      nameEn: 'Varsity Pro',
      asset: 'assets/icons/icon_u_varsitypro.png',
      alias: '.Icon_u_varsitypro',
    ),
    AppIconOption(
      id: 'u_phonepro',
      nameBn: 'ফোন প্রো',
      nameEn: 'Phone Pro',
      asset: 'assets/icons/icon_u_phonepro.png',
      alias: '.Icon_u_phonepro',
    ),
    AppIconOption(
      id: 'u_crownphone',
      nameBn: 'ক্রাউন ফোন',
      nameEn: 'Crown Phone',
      asset: 'assets/icons/icon_u_crownphone.png',
      alias: '.Icon_u_crownphone',
    ),
    AppIconOption(
      id: 'u_robotphone',
      nameBn: 'রোবট ফোন',
      nameEn: 'Robot Phone',
      asset: 'assets/icons/icon_u_robotphone.png',
      alias: '.Icon_u_robotphone',
    ),
    // --- Ready-made designs (10) ---
    AppIconOption(
      id: 'm_crownd',
      nameBn: 'ক্রাউন D',
      nameEn: 'Crown D',
      asset: 'assets/icons/icon_m_crownd.png',
      alias: '.Icon_m_crownd',
    ),
    AppIconOption(
      id: 'm_socialring',
      nameBn: 'সোশ্যাল রিং',
      nameEn: 'Social Ring',
      asset: 'assets/icons/icon_m_socialring.png',
      alias: '.Icon_m_socialring',
    ),
    AppIconOption(
      id: 'm_robot',
      nameBn: 'রোবট',
      nameEn: 'Robot',
      asset: 'assets/icons/icon_m_robot.png',
      alias: '.Icon_m_robot',
    ),
    AppIconOption(
      id: 'm_laptopd',
      nameBn: 'ল্যাপটপ D',
      nameEn: 'Laptop D',
      asset: 'assets/icons/icon_m_laptopd.png',
      alias: '.Icon_m_laptopd',
    ),
    AppIconOption(
      id: 'm_violetroyal',
      nameBn: 'ভায়োলেট রয়েল',
      nameEn: 'Violet Royal',
      asset: 'assets/icons/icon_m_violetroyal.png',
      alias: '.Icon_m_violetroyal',
    ),
    AppIconOption(
      id: 'm_emerald',
      nameBn: 'এমারাল্ড',
      nameEn: 'Emerald',
      asset: 'assets/icons/icon_m_emerald.png',
      alias: '.Icon_m_emerald',
    ),
    AppIconOption(
      id: 'm_sunsetred',
      nameBn: 'সানসেট রেড',
      nameEn: 'Sunset Red',
      asset: 'assets/icons/icon_m_sunsetred.png',
      alias: '.Icon_m_sunsetred',
    ),
    AppIconOption(
      id: 'm_pinkcandy',
      nameBn: 'পিংক ক্যান্ডি',
      nameEn: 'Pink Candy',
      asset: 'assets/icons/icon_m_pinkcandy.png',
      alias: '.Icon_m_pinkcandy',
    ),
    AppIconOption(
      id: 'm_goldcoins',
      nameBn: 'গোল্ড কয়েন',
      nameEn: 'Gold Coins',
      asset: 'assets/icons/icon_m_goldcoins.png',
      alias: '.Icon_m_goldcoins',
    ),
    AppIconOption(
      id: 'm_homeworkbook',
      nameBn: 'হোমওয়ার্ক বুক',
      nameEn: 'Homework Book',
      asset: 'assets/icons/icon_m_homeworkbook.png',
      alias: '.Icon_m_homeworkbook',
    ),
  ];

  static bool isValid(String? id) => all.any((o) => o.id == id);

  static AppIconOption byId(String? id) =>
      all.firstWhere((o) => o.id == id, orElse: () => all.first);
}
