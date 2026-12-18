<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import PlanUpgradeEventsAPI from 'dashboard/api/planUpgradeEvents';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';

// The invite to the Prontuário Auris, the same for every padlock of a Free
// account. Opening it records the padlock click; "Contratar" records the
// interest (the sales team gets a WhatsApp) and thanks the user.
const { t } = useI18n();
const dialogRef = ref(null);
const screen = ref(null);
const sent = ref(false);
const sending = ref(false);

const open = from => {
  screen.value = from;
  sent.value = false;
  PlanUpgradeEventsAPI.create({ kind: 'lock_click', screen: from });
  dialogRef.value.open();
};

const contract = async () => {
  if (sent.value) {
    dialogRef.value.close();
    return;
  }
  sending.value = true;
  try {
    await PlanUpgradeEventsAPI.create({
      kind: 'contract_click',
      screen: screen.value,
    });
    sent.value = true;
  } catch {
    useAlert(t('PRONTUARIO_UPGRADE.ERROR'));
  } finally {
    sending.value = false;
  }
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('PRONTUARIO_UPGRADE.TITLE')"
    width="xl"
    @confirm="contract"
  >
    <p v-if="sent" class="m-0 text-sm font-medium text-n-teal-11">
      {{ t('PRONTUARIO_UPGRADE.SENT') }}
    </p>
    <p v-else class="m-0 text-sm text-n-slate-11">
      {{ t('PRONTUARIO_UPGRADE.TEXT') }}
    </p>
    <template #footer>
      <div class="flex items-center w-full gap-3">
        <Button
          v-if="!sent"
          variant="faded"
          color="slate"
          size="lg"
          :label="t('PRONTUARIO_UPGRADE.NOT_NOW')"
          class="shrink-0"
          type="button"
          @click="dialogRef.close()"
        />
        <Button
          color="blue"
          size="lg"
          :label="
            sent
              ? t('PRONTUARIO_UPGRADE.CLOSE')
              : t('PRONTUARIO_UPGRADE.CONTRACT')
          "
          class="flex-1"
          :is-loading="sending"
          :disabled="sending"
          type="submit"
        />
      </div>
    </template>
  </Dialog>
</template>
