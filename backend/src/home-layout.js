'use strict';

// ---------------------------------------------------------------------------
// Home screen layout — the canonical list of Home sections, in the app's
// factory order. The owner can reorder / hide sections from the Admin Panel;
// the result is stored as ONE app_settings key, `home_layout`, whose value
// is a JSON array like:
//   [{"id":"balance","visible":true},{"id":"invite","visible":false},...]
//
// GET /api/settings serves the normalized array as `homeLayout` and the app
// renders the sections in that order, skipping invisible ones. The ids here
// must match the section ids the Flutter Home screen knows about
// (flutter_app/lib/models/home_layout.dart).
// ---------------------------------------------------------------------------
const HOME_SECTIONS = [
  { id: 'header', name_bn: 'হেডার (লোগো ও শুভেচ্ছা)', name_en: 'Header (Logo & Greeting)' },
  { id: 'notice', name_bn: 'নোটিশ কার্ড', name_en: 'Notice Card' },
  { id: 'banner', name_bn: 'হোম ব্যানার', name_en: 'Home Banner' },
  { id: 'balance', name_bn: 'ব্যালেন্স কার্ড', name_en: 'Balance Card' },
  { id: 'welcome_bonus', name_bn: 'ওয়েলকাম বোনাস কার্ড', name_en: 'Welcome Bonus Card' },
  { id: 'quick_actions', name_bn: 'কুইক অ্যাকশন', name_en: 'Quick Actions' },
  { id: 'link_cards', name_bn: 'লিংক কার্ড', name_en: 'Link Cards' },
  { id: 'more_tasks', name_bn: 'আরও টাস্ক (শীঘ্রই আসছে)', name_en: 'More Tasks (Coming Soon)' },
  { id: 'progress', name_bn: 'আজকের অগ্রগতি', name_en: "Today's Progress" },
  { id: 'invite', name_bn: 'ইনভাইট ব্যানার', name_en: 'Invite Banner' },
];

const HOME_SECTION_IDS = HOME_SECTIONS.map((s) => s.id);

const DEFAULT_HOME_LAYOUT = HOME_SECTIONS.map((s) => ({ id: s.id, visible: true }));

/**
 * Normalize a candidate layout (array, or a JSON string of one) into the
 * stored shape: known section ids only, no duplicates, `visible` coerced to
 * a boolean (anything but explicit false = visible), and any known section
 * missing from the input appended at the end as visible — so a partial save
 * can never make a section vanish from users' Home screens.
 * Returns null when the input is not an array at all (caller decides
 * whether that is a 400 or a fall-back-to-default).
 */
function normalizeHomeLayout(value) {
  let arr = value;
  if (typeof arr === 'string') {
    try { arr = JSON.parse(arr); } catch { return null; }
  }
  if (!Array.isArray(arr)) return null;
  const seen = new Set();
  const out = [];
  for (const item of arr) {
    if (!item || typeof item !== 'object') continue;
    const id = String(item.id || '');
    if (!HOME_SECTION_IDS.includes(id) || seen.has(id)) continue; // drop unknown / duplicate ids
    seen.add(id);
    out.push({ id, visible: item.visible !== false });
  }
  for (const id of HOME_SECTION_IDS) {
    if (seen.has(id)) continue;
    // A section added by a later update (link_cards, v1.1.9) slots into
    // its factory position — right after quick_actions — instead of
    // landing at the very end of a layout saved before it existed.
    if (id === 'link_cards') {
      const at = out.findIndex((s) => s.id === 'quick_actions');
      if (at >= 0) {
        out.splice(at + 1, 0, { id, visible: true });
        continue;
      }
    }
    out.push({ id, visible: true });
  }
  return out;
}

module.exports = { HOME_SECTIONS, HOME_SECTION_IDS, DEFAULT_HOME_LAYOUT, normalizeHomeLayout };
