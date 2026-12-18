import { computed, ref } from 'vue';
import {
  SCREEN_TOURS,
  findTourTarget,
  markTourSeen,
} from 'dashboard/helper/clinicTours';

// One tour at a time for the whole app: the "Ajuda desta tela" button opens it, the ScreenTour
// card (mounted in App.vue) shows it.
const routeName = ref(null);
const steps = ref([]);
const index = ref(0);

export function useScreenTour() {
  const isOpen = computed(() => steps.value.length > 0);
  const total = computed(() => steps.value.length);
  const currentStep = computed(() => steps.value[index.value]);
  const i18nKey = computed(() => SCREEN_TOURS[routeName.value]?.i18nKey);

  // Only the steps whose element is on the screen now. False when there is nothing to show.
  const open = name => {
    const tour = SCREEN_TOURS[name];
    if (!tour) return false;
    const present = tour.steps.filter(step => findTourTarget(step.target));
    if (!present.length) return false;
    routeName.value = name;
    steps.value = present;
    index.value = 0;
    return true;
  };

  // Closing halfway also counts as seen: whoever closed it doesn't want it to reopen by itself.
  const close = () => {
    if (!isOpen.value) return;
    markTourSeen(routeName.value);
    steps.value = [];
    index.value = 0;
  };

  const next = () => {
    if (index.value < total.value - 1) index.value += 1;
    else close();
  };

  const previous = () => {
    if (index.value > 0) index.value -= 1;
  };

  return {
    isOpen,
    total,
    index,
    currentStep,
    i18nKey,
    hasTour: name => !!SCREEN_TOURS[name],
    open,
    close,
    next,
    previous,
  };
}
