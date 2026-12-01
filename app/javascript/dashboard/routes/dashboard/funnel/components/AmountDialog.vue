<script setup>
// Asked when a card moves to "Agendado" (valor esperado) or to
// "Comparecimento (ganho)" (valor realizado), when the account calculates
// revenue and has that item checked (Configurações → Marketing → Pixel e
// Dados). "Manter" moves the card without a value: the AurisChat keeps the
// expected value / the average ticket. Closing the dialog moves the card the
// same way.
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';

import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { formatCurrency } from '../funnelFormatters';

const props = defineProps({
  // 'expected' | 'realized'
  kind: { type: String, default: 'expected' },
  // What the card keeps without a typed value, in reais.
  suggestion: { type: Number, default: 0 },
  locale: { type: String, default: 'pt_BR' },
});

const emit = defineEmits(['confirm', 'close']);

const { t } = useI18n();

const dialogRef = ref(null);
const choice = ref('keep');
const typed = ref('');

const brlFormatter = new Intl.NumberFormat('pt-BR', {
  style: 'currency',
  currency: 'BRL',
});
const parseFromMasked = masked => {
  const digits = (masked || '').replace(/\D/g, '');
  return digits ? Number(digits) / 100 : 0;
};
const onInput = event => {
  typed.value = brlFormatter.format(parseFromMasked(event.target.value));
};

const suggestionLabel = computed(() =>
  formatCurrency(props.suggestion, props.locale)
);
const labels = computed(() =>
  props.kind === 'realized'
    ? {
        title: t('FUNNEL.AMOUNT_DIALOG.REALIZED.TITLE'),
        description: t('FUNNEL.AMOUNT_DIALOG.REALIZED.DESCRIPTION'),
        keep: t('FUNNEL.AMOUNT_DIALOG.REALIZED.KEEP', {
          value: suggestionLabel.value,
        }),
        type: t('FUNNEL.AMOUNT_DIALOG.REALIZED.TYPE'),
      }
    : {
        title: t('FUNNEL.AMOUNT_DIALOG.EXPECTED.TITLE'),
        description: t('FUNNEL.AMOUNT_DIALOG.EXPECTED.DESCRIPTION'),
        keep: t('FUNNEL.AMOUNT_DIALOG.EXPECTED.KEEP', {
          value: suggestionLabel.value,
        }),
        type: t('FUNNEL.AMOUNT_DIALOG.EXPECTED.TYPE'),
      }
);
const typedAmount = computed(() => parseFromMasked(typed.value));
const canConfirm = computed(
  () => choice.value === 'keep' || typedAmount.value > 0
);

const reset = () => {
  choice.value = 'keep';
  typed.value = '';
};

const onConfirm = () => {
  if (!canConfirm.value) return;
  emit('confirm', choice.value === 'type' ? typedAmount.value : null);
  reset();
};

const onClose = () => {
  reset();
  emit('close');
};

defineExpose({
  open: () => dialogRef.value?.open(),
  close: () => dialogRef.value?.close(),
});
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="md"
    :title="labels.title"
    :description="labels.description"
    :confirm-button-label="t('FUNNEL.AMOUNT_DIALOG.CONFIRM')"
    :cancel-button-label="t('FUNNEL.AMOUNT_DIALOG.SKIP')"
    :disable-confirm-button="!canConfirm"
    @confirm="onConfirm"
    @close="onClose"
  >
    <div class="flex flex-col gap-2 text-sm">
      <label
        v-if="suggestion > 0"
        class="flex items-center gap-2 px-3 py-2 rounded-md cursor-pointer hover:bg-n-alpha-2"
        :class="choice === 'keep' ? 'bg-n-alpha-2 ring-1 ring-n-blue-9' : ''"
      >
        <input v-model="choice" type="radio" value="keep" name="amount" />
        <span class="text-n-slate-12">
          {{ labels.keep }}
        </span>
      </label>
      <label
        class="flex flex-col gap-2 px-3 py-2 rounded-md cursor-pointer hover:bg-n-alpha-2"
        :class="choice === 'type' ? 'bg-n-alpha-2 ring-1 ring-n-blue-9' : ''"
      >
        <span class="flex items-center gap-2">
          <input v-model="choice" type="radio" value="type" name="amount" />
          <span class="text-n-slate-12">{{ labels.type }}</span>
        </span>
        <input
          v-if="choice === 'type'"
          :value="typed"
          type="text"
          inputmode="numeric"
          :placeholder="t('FUNNEL.AMOUNT_DIALOG.PLACEHOLDER')"
          class="w-full rounded border border-n-strong bg-n-solid-2 px-3 py-1.5 text-n-slate-12 text-right"
          @input="onInput"
        />
      </label>
    </div>
  </Dialog>
</template>
