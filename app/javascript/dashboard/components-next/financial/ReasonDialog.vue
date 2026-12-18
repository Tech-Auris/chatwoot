<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';

// Asks the reason of a refund or a cancellation (both mandatory, nothing is deleted).
defineProps({
  title: { type: String, required: true },
  isLoading: { type: Boolean, default: false },
});

const emit = defineEmits(['confirm']);
const { t } = useI18n();
const dialog = ref(null);
const reason = ref('');

const open = () => {
  reason.value = '';
  dialog.value.open();
};
const close = () => dialog.value.close();

defineExpose({ open, close });
</script>

<template>
  <Dialog
    ref="dialog"
    :title="title"
    :description="t('FINANCIAL.REASON.DESCRIPTION')"
    :confirm-button-label="t('FINANCIAL.REASON.CONFIRM')"
    :disable-confirm-button="!reason.trim()"
    :is-loading="isLoading"
    @confirm="emit('confirm', reason.trim())"
  >
    <Input v-model="reason" :label="t('FINANCIAL.REASON.LABEL')" />
  </Dialog>
</template>
