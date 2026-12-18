<script setup>
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

// The invitation to the Padrão plan, opened by a padlocked item. "Contratar"
// only registers the interest: no payment.
const props = defineProps({
  feature: { type: String, required: true },
});
const emit = defineEmits(['close']);

const { t } = useI18n();
const dialog = ref(null);
const sending = ref(false);

const hire = async () => {
  sending.value = true;
  try {
    await VirtualClinicAPI.registerUpgradeInterest(props.feature);
    useAlert(t('VIRTUAL_CLINIC.HUB.PLAN.THANKS'));
    dialog.value.close();
  } finally {
    sending.value = false;
  }
};

onMounted(() => dialog.value.open());
</script>

<template>
  <Dialog
    ref="dialog"
    width="md"
    :title="t('VIRTUAL_CLINIC.HUB.PLAN.TITLE')"
    :description="
      t(`VIRTUAL_CLINIC.HUB.PLAN.FEATURES.${feature.toUpperCase()}`)
    "
    :confirm-button-label="t('VIRTUAL_CLINIC.HUB.PLAN.HIRE')"
    :is-loading="sending"
    @confirm="hire"
    @close="emit('close')"
  >
    <p class="text-sm text-n-slate-11">
      {{ t('VIRTUAL_CLINIC.HUB.PLAN.BODY') }}
    </p>
  </Dialog>
</template>
