import { computed } from 'vue';
import { useAccount } from './useAccount';

// The account's plan of the Prontuário Auris: Padrão when `erp_enabled` is on
// (a Super Admin toggle), Free otherwise.
export function useErpPlan() {
  const { currentAccount } = useAccount();
  const isPadrao = computed(() => currentAccount.value?.erp_enabled === true);
  const isFree = computed(() => !isPadrao.value);
  return { isPadrao, isFree };
}
