import { computed } from 'vue';
import { useUISettings } from 'dashboard/composables/useUISettings';

// The memory column of the Auris Agents Equipe screen: open or folded, saved
// per person. Until they choose, it starts open on wide screens only.
const WIDE_SCREEN = 1280;

export function useMemoryPanel() {
  const { uiSettings, updateUISettings } = useUISettings();
  const open = computed(() => {
    const saved = uiSettings.value?.auris_agents_memory_open;
    return typeof saved === 'boolean'
      ? saved
      : window.innerWidth >= WIDE_SCREEN;
  });
  const toggle = () =>
    updateUISettings({ auris_agents_memory_open: !open.value });
  return { open, toggle };
}
