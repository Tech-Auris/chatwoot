import { computed, ref } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import ClinicReadinessAPI from 'dashboard/api/clinicReadiness';

// One copy for the whole app: the overview page and the "Cadastro essencial" pill read the same
// readiness, so a reload on the page also updates the pill.
const readiness = ref(null);
const loadedFor = ref(null);

export function useClinicReadiness() {
  const accountId = useMapGetter('getCurrentAccountId');
  const accountGetter = useMapGetter('accounts/getAccount');
  const currentRole = useMapGetter('getCurrentRole');

  // Accounts migrated off the Dashboard, for administrators and managers.
  const isAvailable = computed(
    () =>
      accountGetter.value(accountId.value)?.internal_onboarding_migrated ===
        true && ['administrator', 'manager'].includes(currentRole.value)
  );

  const load = async () => {
    if (!isAvailable.value) {
      readiness.value = null;
      return;
    }
    const id = accountId.value;
    const { data } = await ClinicReadinessAPI.show();
    if (id !== accountId.value) return;
    readiness.value = data.payload;
    loadedFor.value = id;
  };

  return {
    readiness: computed(() =>
      loadedFor.value === accountId.value ? readiness.value : null
    ),
    isAvailable,
    load,
  };
}
