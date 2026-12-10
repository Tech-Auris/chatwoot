<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import SectionLayout from './SectionLayout.vue';
import Switch from 'next/switch/Switch.vue';

// "Aprovar tickets antes de enviar para a Auris": tickets of whoever lacks
// the "Aprovar tickets" permission wait for an approver in Meus Tickets.
// Administrators and managers turn it on; the server refuses while the
// account has no manager nor anyone else holding the permission.
const { t } = useI18n();
const store = useStore();
const { currentAccount } = useAccount();
const isEnabled = ref(false);

watch(
  currentAccount,
  () => {
    isEnabled.value =
      currentAccount.value?.settings?.ticket_approval_required === true;
  },
  { deep: true, immediate: true }
);

const toggle = async () => {
  try {
    await store.dispatch('accounts/updateTicketApproval', {
      enabled: isEnabled.value,
    });
    useAlert(t('GENERAL_SETTINGS.FORM.TICKET_APPROVAL.API.SUCCESS'));
  } catch (error) {
    isEnabled.value = !isEnabled.value;
    useAlert(
      error?.response?.data?.error ||
        t('GENERAL_SETTINGS.FORM.TICKET_APPROVAL.API.ERROR')
    );
  }
};
</script>

<template>
  <SectionLayout
    :title="t('GENERAL_SETTINGS.FORM.TICKET_APPROVAL.TITLE')"
    :description="t('GENERAL_SETTINGS.FORM.TICKET_APPROVAL.NOTE')"
    with-border
  >
    <template #headerActions>
      <div class="flex justify-end">
        <Switch v-model="isEnabled" @change="toggle" />
      </div>
    </template>
  </SectionLayout>
</template>
