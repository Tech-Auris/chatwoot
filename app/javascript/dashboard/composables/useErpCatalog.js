import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';

// The clinic's connected ERP (by its name, empty without one) and the categories it lists, to
// link the clinic records to its items. The Auris team (SuperAdmin) may also type a code.
export function useErpCatalog() {
  const accountId = useMapGetter('getCurrentAccountId');
  const accountGetter = useMapGetter('accounts/getAccount');
  const currentUser = useMapGetter('getCurrentUser');

  const account = computed(() => accountGetter.value(accountId.value) || {});
  const erpName = computed(() => account.value.erp_catalog_name || '');
  const isConnected = computed(() => !!erpName.value);
  const canList = category =>
    (account.value.erp_catalog_categories || []).includes(category);
  const isSuperAdmin = computed(() => currentUser.value?.type === 'SuperAdmin');

  return { erpName, isConnected, canList, isSuperAdmin };
}

// Active records with an ERP code over all active records.
export const erpLinkCount = (records = []) => {
  const active = records.filter(record => record.active !== false);
  return {
    linked: active.filter(record => record.integration_code).length,
    total: active.length,
  };
};
