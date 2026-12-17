<script setup>
// The "Geral" group on Pixel e Dados: "Quero calcular Faturamento e ROAS".
// With Sim, the average ticket (in BRL, required) and the checklist of what
// the funnel shows and asks: the estimate before the booking, the expected
// value on Agendado and the realized value on Comparecimento (ganho). With
// Não, the funnel shows no values and the reports have no revenue or ROAS.
//
// The ticket is a masked text field: every keystroke gets stripped to
// digits, treated as cents, and re-rendered as "R$ 1.500,00".
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';

const { t } = useI18n();
const { currentAccount, updateAccount } = useAccount();

const CHECKLIST_KEYS = [
  'revenue_estimate_enabled',
  'ask_expected_amount',
  'ask_realized_amount',
];
const checklistItems = computed(() => [
  {
    key: 'revenue_estimate_enabled',
    title: t('MARKETING_ANALYTICS.GENERAL.CHECKLIST.ESTIMATE.TITLE'),
    description: t(
      'MARKETING_ANALYTICS.GENERAL.CHECKLIST.ESTIMATE.DESCRIPTION'
    ),
  },
  {
    key: 'ask_expected_amount',
    title: t('MARKETING_ANALYTICS.GENERAL.CHECKLIST.EXPECTED.TITLE'),
    description: t(
      'MARKETING_ANALYTICS.GENERAL.CHECKLIST.EXPECTED.DESCRIPTION'
    ),
  },
  {
    key: 'ask_realized_amount',
    title: t('MARKETING_ANALYTICS.GENERAL.CHECKLIST.REALIZED.TITLE'),
    description: t(
      'MARKETING_ANALYTICS.GENERAL.CHECKLIST.REALIZED.DESCRIPTION'
    ),
  },
]);

const isSaving = ref(false);
const displayValue = ref('');
const trackingEnabled = ref(false);
const checklist = ref({});

const brlFormatter = new Intl.NumberFormat('pt-BR', {
  style: 'currency',
  currency: 'BRL',
});

const formatFromNumber = value => brlFormatter.format(Number(value) || 0);

const parseFromMasked = masked => {
  const digits = (masked || '').replace(/\D/g, '');
  return digits ? Number(digits) / 100 : 0;
};

const savedSettings = () => currentAccount.value?.settings || {};

const syncFromAccount = () => {
  const settings = savedSettings();
  displayValue.value = formatFromNumber(
    Number(currentAccount.value?.average_ticket) || 0
  );
  trackingEnabled.value = settings.revenue_tracking_enabled === true;
  // Turning it on for the first time comes with every item checked.
  checklist.value = Object.fromEntries(
    CHECKLIST_KEYS.map(key => [key, settings[key] ?? true])
  );
};

watch(
  currentAccount,
  () => {
    syncFromAccount();
  },
  { immediate: true }
);

const onInput = event => {
  displayValue.value = formatFromNumber(parseFromMasked(event.target.value));
};

const currentNumber = computed(() => parseFromMasked(displayValue.value));
const ticketMissing = computed(
  () => trackingEnabled.value && currentNumber.value <= 0
);

const payload = computed(() => ({
  average_ticket: currentNumber.value,
  revenue_tracking_enabled: trackingEnabled.value,
  ...checklist.value,
}));

const isDirty = computed(() => {
  const settings = savedSettings();
  if (
    currentNumber.value !== (Number(currentAccount.value?.average_ticket) || 0)
  )
    return true;
  if (trackingEnabled.value !== (settings.revenue_tracking_enabled === true))
    return true;
  return (
    trackingEnabled.value &&
    CHECKLIST_KEYS.some(key => checklist.value[key] !== settings[key])
  );
});

const save = async () => {
  if (ticketMissing.value) return;
  isSaving.value = true;
  try {
    await updateAccount(payload.value);
    useAlert(t('MARKETING_ANALYTICS.GENERAL.SAVE_SUCCESS'));
    syncFromAccount();
  } catch (error) {
    useAlert(
      error?.response?.data?.message ||
        t('MARKETING_ANALYTICS.GENERAL.SAVE_ERROR')
    );
  } finally {
    isSaving.value = false;
  }
};
</script>

<template>
  <section
    class="rounded-card border border-n-weak bg-n-solid-1 shadow-card p-6"
  >
    <header class="flex items-start justify-between gap-4 mb-4">
      <div>
        <h3 class="mb-0 font-display text-base font-bold text-n-slate-12">
          {{ t('MARKETING_ANALYTICS.GENERAL.TITLE') }}
        </h3>
        <p class="text-sm text-n-slate-11 mt-1">
          {{ t('MARKETING_ANALYTICS.GENERAL.DESCRIPTION') }}
        </p>
      </div>
    </header>

    <form class="flex flex-col gap-4" @submit.prevent="save">
      <fieldset class="flex flex-col gap-2 text-sm">
        <legend class="text-n-slate-12 font-medium mb-1">
          {{ t('MARKETING_ANALYTICS.GENERAL.REVENUE_TRACKING') }}
        </legend>
        <label class="flex items-center gap-2 text-n-slate-12">
          <input v-model="trackingEnabled" type="radio" :value="true" />
          {{ t('MARKETING_ANALYTICS.GENERAL.YES') }}
        </label>
        <label class="flex items-center gap-2 text-n-slate-12">
          <input v-model="trackingEnabled" type="radio" :value="false" />
          {{ t('MARKETING_ANALYTICS.GENERAL.NO') }}
        </label>
      </fieldset>

      <template v-if="trackingEnabled">
        <label class="flex flex-col gap-1 text-sm md:w-1/2">
          <span class="text-n-slate-11">
            {{ t('MARKETING_ANALYTICS.GENERAL.AVERAGE_TICKET') }}
          </span>
          <input
            :value="displayValue"
            type="text"
            inputmode="numeric"
            class="w-full rounded border bg-n-solid-2 px-3 py-1.5 text-n-slate-12 text-right"
            :class="ticketMissing ? 'border-n-ruby-9' : 'border-n-strong'"
            @input="onInput"
          />
          <span v-if="ticketMissing" class="text-xs text-n-ruby-11">
            {{ t('MARKETING_ANALYTICS.GENERAL.AVERAGE_TICKET_REQUIRED') }}
          </span>
        </label>

        <div class="flex flex-col gap-2 text-sm">
          <label
            v-for="item in checklistItems"
            :key="item.key"
            class="flex items-start gap-2"
          >
            <input
              v-model="checklist[item.key]"
              type="checkbox"
              class="mt-0.5"
            />
            <span class="flex flex-col">
              <span class="text-n-slate-12">{{ item.title }}</span>
              <span class="text-xs text-n-slate-11">{{
                item.description
              }}</span>
            </span>
          </label>
        </div>
      </template>

      <div class="flex justify-end">
        <button
          type="submit"
          :disabled="!isDirty || isSaving || ticketMissing"
          class="rounded bg-n-brand hover:bg-n-brand/90 text-white px-3 py-1.5 text-sm font-medium disabled:opacity-50"
        >
          {{ t('MARKETING_ANALYTICS.SAVE') }}
        </button>
      </div>
    </form>
  </section>
</template>
