import { computed } from 'vue';
import { useAccount } from './useAccount';

// The account's plan of the Prontuário Auris: Padrão when `erp_enabled` is on
// (a Super Admin toggle), Free otherwise. `hasExternalErp`: the account schedules in
// an external ERP (`erp_source_id`), the only case where a patient's ERP id means something.
export function useErpPlan() {
  const { currentAccount } = useAccount();
  const isPadrao = computed(() => currentAccount.value?.erp_enabled === true);
  const isFree = computed(() => !isPadrao.value);
  const hasExternalErp = computed(() => !!currentAccount.value?.erp_source_id);
  return { isPadrao, isFree, hasExternalErp };
}
