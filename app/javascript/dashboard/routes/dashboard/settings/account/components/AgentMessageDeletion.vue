<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import SectionLayout from './SectionLayout.vue';
import Switch from 'next/switch/Switch.vue';

const { t } = useI18n();
const isEnabled = ref(false);

const { currentAccount, updateAccount } = useAccount();

watch(
  currentAccount,
  () => {
    const { disable_agent_message_deletion } =
      currentAccount.value?.settings || {};
    isEnabled.value = !!disable_agent_message_deletion;
  },
  { deep: true, immediate: true }
);

const toggleAgentMessageDeletion = async () => {
  try {
    await updateAccount({ disable_agent_message_deletion: isEnabled.value });
    useAlert(t('GENERAL_SETTINGS.FORM.AGENT_MESSAGE_DELETION.API.SUCCESS'));
  } catch (error) {
    useAlert(t('GENERAL_SETTINGS.FORM.AGENT_MESSAGE_DELETION.API.ERROR'));
  }
};
</script>

<template>
  <SectionLayout
    :title="t('GENERAL_SETTINGS.FORM.AGENT_MESSAGE_DELETION.TITLE')"
    :description="t('GENERAL_SETTINGS.FORM.AGENT_MESSAGE_DELETION.NOTE')"
    with-border
  >
    <template #headerActions>
      <div class="flex justify-end">
        <Switch v-model="isEnabled" @change="toggleAgentMessageDeletion" />
      </div>
    </template>
  </SectionLayout>
</template>
