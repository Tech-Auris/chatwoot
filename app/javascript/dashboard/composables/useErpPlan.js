import { computed } from 'vue';
import { useAccount } from './useAccount';

// Google Calendar's `erp_sources` id (the Supabase `integration_type` id; see
// Agenda::Source::SOURCES): a calendar, not an ERP with patient records.
const GOOGLE_CALENDAR_ERP_SOURCE_ID = 1;

// The account's plan of the Prontuário Auris: Padrão when `erp_enabled` is on
// (a Super Admin toggle), Free otherwise. `hasExternalErp`: the account schedules in
// an external ERP (`erp_source_id`, Google Calendar aside), the only case where a
// patient's ERP id means something.
export function useErpPlan() {
  const { currentAccount } = useAccount();
  const isPadrao = computed(() => currentAccount.value?.erp_enabled === true);
  const isFree = computed(() => !isPadrao.value);
  const hasExternalErp = computed(() => {
    const id = currentAccount.value?.erp_source_id;
    return !!id && id !== GOOGLE_CALENDAR_ERP_SOURCE_ID;
  });
  return { isPadrao, isFree, hasExternalErp };
}
