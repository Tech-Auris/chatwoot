import { computed, ref } from 'vue';
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useClinicReadiness } from 'dashboard/composables/useClinicReadiness';
import {
  WELCOME_SEEN_KEY,
  dismissWelcome,
  isWelcomeDismissed,
  shouldShowWelcome,
  welcomeSlides,
} from 'dashboard/helper/clinicWelcome';

// One flag for the whole app: the screen tour waits while the welcome is open.
const dismissed = ref(isWelcomeDismissed());

export function useClinicWelcome() {
  const router = useRouter();
  const accountId = useMapGetter('getCurrentAccountId');
  const { uiSettings, updateUISettings } = useUISettings();
  const { readiness, isAvailable } = useClinicReadiness();

  const isVisible = computed(() =>
    shouldShowWelcome({
      isAvailable: isAvailable.value,
      uiSettings: uiSettings.value,
      dismissed: dismissed.value,
    })
  );
  const slides = computed(() => welcomeSlides(readiness.value?.score));

  // Every way out ("Pular", "Concluir", "Acessar Painel") stamps the user and lands on the clinic
  // overview. `query` carries the guided setup request (`guided=1`).
  const finish = (query = {}) => {
    dismissWelcome();
    dismissed.value = true;
    updateUISettings({ [WELCOME_SEEN_KEY]: new Date().toISOString() });
    router.push({
      name: 'clinic_overview_index',
      params: { accountId: accountId.value },
      query,
    });
  };

  // The overview opens the guided setup when it sees `?guided=1` (guided setup story).
  const startGuidedSetup = () => finish({ guided: '1' });

  return { isVisible, slides, finish, startGuidedSetup };
}
