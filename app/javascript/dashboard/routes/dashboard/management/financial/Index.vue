<script setup>
import { ref, computed, watch, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import ReceivablesAPI from 'dashboard/api/receivables';
import ClinicUnitsAPI from 'dashboard/api/clinicUnits';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import LockedFeaturePreview from 'dashboard/components-next/prontuario/LockedFeaturePreview.vue';
import InvoiceDrawer from 'dashboard/components-next/financial/InvoiceDrawer.vue';
import NewInvoiceDialog from 'dashboard/components-next/financial/NewInvoiceDialog.vue';
import { formatCents } from 'shared/helpers/currencyHelper';
import {
  STATUS_CLASSES,
  STATUSES,
  formatDay,
  sourceText,
} from 'dashboard/components-next/financial/receivables';

// Financeiro › Contas a receber (Padrão plan): the installments due in the
// month, by unit, payer and status, with the month's cards (to receive =
// received + open + overdue). A row opens the charge to register a payment,
// refund one or cancel the charge. On Free: the sample with the upgrade invite.
const { t } = useI18n();
const { isFree } = useErpPlan();

const CARDS = [
  ['to_receive_cents', 'TO_RECEIVE', 'text-n-slate-12'],
  ['received_cents', 'RECEIVED', 'text-n-teal-11'],
  ['open_cents', 'OPEN', 'text-n-slate-12'],
  ['overdue_cents', 'OVERDUE', 'text-n-ruby-11'],
];

const month = ref(new Date().toISOString().slice(0, 7));
const unitId = ref('');
const payerKind = ref('');
const status = ref('');
const units = ref([]);
const rows = ref([]);
const summary = ref({});
const loading = ref(false);
const error = ref(false);
const selected = ref(null);
const newInvoice = ref(null);

const fetchRows = async () => {
  if (isFree.value) return;
  loading.value = true;
  error.value = false;
  try {
    const { data } = await ReceivablesAPI.list({
      month: month.value,
      clinic_unit_id: unitId.value || undefined,
      payer_kind: payerKind.value || undefined,
      status: status.value || undefined,
    });
    rows.value = data.payload;
    summary.value = data.summary;
  } catch {
    error.value = true;
  } finally {
    loading.value = false;
  }
};

onMounted(async () => {
  if (isFree.value) return;
  const { data } = await ClinicUnitsAPI.get();
  units.value = data.payload.filter(unit => unit.active !== false);
});

watch([month, unitId, payerKind, status], fetchRows, { immediate: true });

const unitOptions = computed(() => [
  { value: '', label: t('FINANCIAL.ALL_UNITS') },
  ...units.value.map(unit => ({ value: unit.id, label: unit.name })),
]);
const payerOptions = computed(() => [
  { value: '', label: t('FINANCIAL.ALL_PAYERS') },
  ...['patient', 'insurer'].map(kind => ({
    value: kind,
    label: t(`FINANCIAL.PAYER_KIND.${kind}`),
  })),
]);
const statusOptions = computed(() => [
  { value: '', label: t('FINANCIAL.ALL_STATUSES') },
  ...STATUSES.map(item => ({
    value: item,
    label: t(`FINANCIAL.STATUS.${item}`),
  })),
]);

const selectedKey = computed(() =>
  selected.value ? `${selected.value.invoiceId}` : null
);
const openRow = row => {
  selected.value = { invoiceId: row.invoice.id, installmentId: row.id };
};
</script>

<template>
  <LockedFeaturePreview v-if="isFree" screen="financial" />
  <div v-else class="flex w-full h-full overflow-hidden bg-n-solid-1">
    <div class="flex flex-col flex-1 min-w-0 overflow-y-auto">
      <div class="px-6 pt-5 pb-4 border-b border-n-weak">
        <div class="flex items-start justify-between gap-4">
          <h1 class="m-0 text-2xl font-semibold text-n-slate-12">
            <span class="text-base font-normal text-n-slate-11">
              {{ t('FINANCIAL.BREADCRUMB') }} /
            </span>
            {{ t('FINANCIAL.TITLE') }}
          </h1>
          <Button
            :label="t('FINANCIAL.NEW')"
            icon="i-lucide-plus"
            size="sm"
            @click="newInvoice.open()"
          />
        </div>
        <div class="flex flex-wrap items-center gap-2 mt-4">
          <Input v-model="month" type="month" class="w-full sm:w-48" />
          <Select v-model="unitId" :options="unitOptions" />
          <Select v-model="payerKind" :options="payerOptions" />
          <Select v-model="status" :options="statusOptions" />
        </div>
      </div>

      <div class="grid grid-cols-2 gap-3 px-6 pt-4 lg:grid-cols-4">
        <div
          v-for="[key, label, color] in CARDS"
          :key="key"
          class="flex flex-col gap-1 p-4 rounded-xl outline outline-1 outline-n-weak"
        >
          <span class="text-sm text-n-slate-11">
            {{ t(`FINANCIAL.CARDS.${label}`) }}
          </span>
          <span class="text-xl font-semibold" :class="color">
            {{ formatCents(summary[key]) }}
          </span>
        </div>
      </div>

      <div class="px-6 py-4">
        <Spinner v-if="loading && !rows.length" class="mx-auto" />
        <p v-else-if="error" class="text-sm text-n-ruby-11">
          {{ t('FINANCIAL.ERROR') }}
        </p>
        <p v-else-if="!rows.length" class="text-sm text-n-slate-11">
          {{ t('FINANCIAL.EMPTY') }}
        </p>
        <table v-else class="w-full text-sm text-left">
          <thead class="text-xs uppercase text-n-slate-11">
            <tr>
              <th class="py-2 pr-3 font-medium">
                {{ t('FINANCIAL.COLUMNS.DUE') }}
              </th>
              <th class="py-2 pr-3 font-medium">
                {{ t('FINANCIAL.COLUMNS.PAYER') }}
              </th>
              <th class="py-2 pr-3 font-medium">
                {{ t('FINANCIAL.COLUMNS.SOURCE') }}
              </th>
              <th class="py-2 pr-3 font-medium">
                {{ t('FINANCIAL.COLUMNS.INSTALLMENT') }}
              </th>
              <th class="py-2 pr-3 font-medium">
                {{ t('FINANCIAL.COLUMNS.AMOUNT') }}
              </th>
              <th class="py-2 font-medium">
                {{ t('FINANCIAL.COLUMNS.STATUS') }}
              </th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="row in rows"
              :key="row.id"
              class="border-t cursor-pointer border-n-weak hover:bg-n-alpha-1"
              :class="selectedKey === `${row.invoice.id}` ? 'bg-n-alpha-1' : ''"
              @click="openRow(row)"
            >
              <td class="py-3 pr-3 text-n-slate-12">
                {{ formatDay(row.due_on) }}
              </td>
              <td class="py-3 pr-3 text-n-slate-12">
                {{ row.invoice.payer_name }}
              </td>
              <td class="py-3 pr-3 text-n-slate-11">
                {{ sourceText(t, row.invoice) }}
              </td>
              <td class="py-3 pr-3 text-n-slate-11">
                {{ row.number }}/{{ row.installments_count }}
              </td>
              <td class="py-3 pr-3 text-n-slate-12">
                {{ formatCents(row.amount_cents) }}
              </td>
              <td class="py-3">
                <span
                  class="px-2 text-xs leading-5 rounded"
                  :class="STATUS_CLASSES[row.status]"
                >
                  {{ t(`FINANCIAL.STATUS.${row.status}`) }}
                </span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    <InvoiceDrawer
      v-if="selected"
      :key="selected.invoiceId"
      :invoice-id="selected.invoiceId"
      :installment-id="selected.installmentId"
      @changed="fetchRows"
      @close="selected = null"
    />
    <NewInvoiceDialog ref="newInvoice" :units="units" @created="fetchRows" />
  </div>
</template>
