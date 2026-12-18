<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import ReceivablesAPI from 'dashboard/api/receivables';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import InvoiceDrawer from './InvoiceDrawer.vue';
import { formatCents } from 'shared/helpers/currencyHelper';
import { STATUS_CLASSES, formatDate, sourceText } from './receivables';

// The patient's charges and payments (every month), on the patient page. A row
// opens the charge to register a payment or refund one.
const props = defineProps({
  patientId: { type: [String, Number], required: true },
});

const { t } = useI18n();
const rows = ref([]);
const loading = ref(false);
const selected = ref(null);

const load = async () => {
  loading.value = true;
  try {
    const { data } = await ReceivablesAPI.list({ patient_id: props.patientId });
    rows.value = data.payload;
  } finally {
    loading.value = false;
  }
};

watch(() => props.patientId, load, { immediate: true });
</script>

<template>
  <div class="flex flex-col gap-2">
    <Spinner v-if="loading && !rows.length" class="self-center" />
    <p v-else-if="!rows.length" class="mb-0 text-sm text-n-slate-11">
      {{ t('FINANCIAL.PATIENT.EMPTY') }}
    </p>
    <button
      v-for="row in rows"
      :key="row.id"
      type="button"
      class="flex flex-wrap items-center justify-between gap-2 px-3 py-2 text-left rounded-lg outline outline-1 outline-n-weak hover:bg-n-alpha-1"
      @click="selected = { invoiceId: row.invoice.id, installmentId: row.id }"
    >
      <span class="text-sm text-n-slate-12">
        {{ formatDate(row.due_on) }} · {{ sourceText(t, row.invoice) }} ·
        {{ row.number }}/{{ row.installments_count }}
      </span>
      <span class="flex items-center gap-2">
        <span class="text-sm font-medium text-n-slate-12">
          {{ formatCents(row.amount_cents) }}
        </span>
        <span
          class="px-2 text-xs leading-5 rounded"
          :class="STATUS_CLASSES[row.status]"
        >
          {{ t(`FINANCIAL.STATUS.${row.status}`) }}
        </span>
      </span>
    </button>
    <div
      v-if="selected"
      class="fixed inset-y-0 right-0 z-50 flex max-w-full shadow-xl"
    >
      <InvoiceDrawer
        :key="selected.invoiceId"
        :invoice-id="selected.invoiceId"
        :installment-id="selected.installmentId"
        @changed="load"
        @close="selected = null"
      />
    </div>
  </div>
</template>
