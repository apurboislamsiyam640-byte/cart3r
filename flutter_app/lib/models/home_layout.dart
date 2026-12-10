/// Home screen layout: which sections the Home screen shows, and in what
/// order. The owner arranges this from the Admin Panel ("হোম স্ক্রিন সাজাও");
/// it is stored on the server as the `home_layout` app-setting and served
/// to the app as `homeLayout` by GET /settings, so changes take effect
/// without a new APK.
///
/// The canonical section list below MUST match the backend's
/// backend/src/home-layout.js — same ids, same factory order.
class HomeSectionSetting {
  final String id;
  final bool visible;

  const HomeSectionSetting({required this.id, this.visible = true});

  factory HomeSectionSetting.fromJson(Map<String, dynamic> json) =>
      HomeSectionSetting(
        id: json['id']?.toString() ?? '',
        visible: json['visible'] != false,
      );

  Map<String, dynamic> toJson() => {'id': id, 'visible': visible};

  HomeSectionSetting copyWith({bool? visible}) =>
      HomeSectionSetting(id: id, visible: visible ?? this.visible);
}

/// Display metadata for one Home section (Admin Panel labels).
class HomeSectionDef {
  final String id;
  final String nameBn;
  final String nameEn;

  const HomeSectionDef(this.id, this.nameBn, this.nameEn);
}

class HomeLayout {
  HomeLayout._();

  /// Every Home section that exists, in factory (default) order.
  static const List<HomeSectionDef> sections = [
    HomeSectionDef('header', 'হেডার (লোগো ও শুভেচ্ছা)', 'Header (Logo & Greeting)'),
    HomeSectionDef('notice', 'নোটিশ কার্ড', 'Notice Card'),
    HomeSectionDef('banner', 'হোম ব্যানার', 'Home Banner'),
    HomeSectionDef('balance', 'ব্যালেন্স কার্ড', 'Balance Card'),
    HomeSectionDef('welcome_bonus', 'ওয়েলকাম বোনাস কার্ড', 'Welcome Bonus Card'),
    HomeSectionDef('quick_actions', 'কুইক অ্যাকশন', 'Quick Actions'),
    HomeSectionDef('link_cards', 'লিংক কার্ড', 'Link Cards'),
    HomeSectionDef('more_tasks', 'আরও টাস্ক (শীঘ্রই আসছে)', 'More Tasks (Coming Soon)'),
    HomeSectionDef('progress', 'আজকের অগ্রগতি', "Today's Progress"),
    HomeSectionDef('invite', 'ইনভাইট ব্যানার', 'Invite Banner'),
  ];

  static List<String> get knownIds => sections.map((s) => s.id).toList();

  static HomeSectionDef? defOf(String id) {
    for (final s in sections) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Factory layout: every section, in default order, all visible.
  static List<HomeSectionSetting> get defaults =>
      sections.map((s) => HomeSectionSetting(id: s.id)).toList();

  /// Parse a raw stored layout (a JSON list of {id, visible} maps, in either
  /// the camelCase `homeLayout` or snake_case `home_layout` shape) into
  /// settings, dropping entries that are not usable maps. Does NOT merge
  /// with the canonical list — call [resolve] for that.
  static List<HomeSectionSetting> parse(dynamic raw) {
    if (raw is! List) return const [];
    final out = <HomeSectionSetting>[];
    for (final e in raw) {
      if (e is Map) {
        final s = HomeSectionSetting.fromJson(e.cast<String, dynamic>());
        if (s.id.isNotEmpty) out.add(s);
      }
    }
    return out;
  }

  /// Merge a stored layout with the canonical section list:
  /// - stored order wins, unknown ids are dropped, duplicates removed;
  /// - sections missing from the stored layout (e.g. added by a future app
  ///   update) are appended at the end, visible, rather than vanishing;
  /// - an empty/unusable stored layout yields the factory defaults, i.e.
  ///   exactly how Home has always rendered.
  static List<HomeSectionSetting> resolve(List<HomeSectionSetting> stored) {
    final seen = <String>{};
    final out = <HomeSectionSetting>[];
    for (final s in stored) {
      if (defOf(s.id) == null || !seen.add(s.id)) continue;
      out.add(s);
    }
    for (final def in sections) {
      if (!seen.add(def.id)) continue;
      // A section added by a later update (link_cards, v1.1.9) slots into
      // its factory position — right after quick_actions — instead of
      // landing at the very end of a layout saved before it existed.
      if (def.id == 'link_cards') {
        final at = out.indexWhere((s) => s.id == 'quick_actions');
        if (at >= 0) {
          out.insert(at + 1, HomeSectionSetting(id: def.id));
          continue;
        }
      }
      out.add(HomeSectionSetting(id: def.id));
    }
    return out;
  }
}
