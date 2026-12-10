import { ref, computed } from 'vue';
import RetrospectiveAPI from 'dashboard/api/retrospective';
import { useUISettings } from 'dashboard/composables/useUISettings';

export const RETROSPECTIVE_YEAR = 2026;
const SEEN_KEY = 'retrospective_2026_seen_at';
const FONTS = [
  ['Red Hat Display', 'RedHatDisplay', '300 900'],
  ['Red Hat Text', 'RedHatText', '300 700'],
  ['Red Hat Mono', 'RedHatMono', '400 500'],
];

// Shared by the banner, the profile menu and the modal.
const retrospective = ref(null);
const isOpen = ref(false);
let loadedAccountId = null;
let fontsLoaded = false;

// The Red Hat fonts only load when the modal opens, so the rest of the app
// keeps its own font.
const loadFonts = () => {
  if (fontsLoaded) return;
  fontsLoaded = true;
  FONTS.forEach(([family, file, weight]) => {
    const font = new FontFace(
      family,
      `url(/retrospective/fonts/${file}.woff2)`,
      { weight }
    );
    document.fonts.add(font);
    font.load();
  });
};

// Closing it once stops it from opening by itself, except for a mark left
// during the preview (before the campaign starts): on 15/12 it opens again.
export const shouldAutoOpen = (seenAt, startsAt, now = new Date()) => {
  if (!seenAt) return true;
  const start = new Date(startsAt);
  return now >= start && new Date(seenAt) < start;
};

export function useRetrospective() {
  const { uiSettings, updateUISettings } = useUISettings();

  const open = () => {
    loadFonts();
    isOpen.value = true;
  };

  const close = () => {
    isOpen.value = false;
    updateUISettings({ [SEEN_KEY]: new Date().toISOString() });
  };

  const load = async accountId => {
    if (loadedAccountId === accountId) return;
    loadedAccountId = accountId;
    retrospective.value = null;
    const { data } = await RetrospectiveAPI.get(RETROSPECTIVE_YEAR);
    // 204 when the account has nothing to show.
    retrospective.value = data || null;
    if (
      retrospective.value &&
      shouldAutoOpen(uiSettings.value[SEEN_KEY], retrospective.value.starts_at)
    ) {
      open();
    }
  };

  return {
    retrospective,
    isOpen,
    isAvailable: computed(() => !!retrospective.value),
    load,
    open,
    close,
  };
}
