<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ReceivablesAPI from 'dashboard/api/receivables';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ReasonDialog from './ReasonDialog.vue';
import { formatCents, parseReaisToCents } from 'shared/helpers/currencyHelper';
import {
  STATUS_CLASSES,
  INTERNAL_METHODS,
  CARD_METHODS,
  CARD_BRANDS,
  formatDate,
  sourceText,
} from './receivables';

// A charge of Contas a receber: its items, installments and payments, the
// "Registrar pagamento" form for the chosen installment (partial payments are
// fine), refunding a payment and cancelling the charge, both with a reason.
const props = defineProps({
  invoiceId: { type: Number, required: true },
  installmentId: { type: Number, default: null },
});

const emit = defineEmits(['changed', 'close']);
const { t } = useI18n();

const SELECT_CLASS = '!w-full [&>select]:w-full';

const invoice = ref(null);
const loading = ref(false);
const saving = ref(false);
const unitMethods = ref([]);
const selectedId = ref(null);
const form = ref({});
const reasonDialog = ref(null);
const reasonTarget = ref(null);

const installments = computed(() => invoice.value?.installments || []);
const selected = computed(() =>
  installments.value.find(item => item.id === selectedId.value)
);
const payable = computed(
  () =>
    selected.value &&
    invoice.value.status !== 'canceled' &&
    selected.value.remaining_cents > 0
);
const methods = computed(() => [...unitMethods.value, ...INTERNAL_METHODS]);
const methodOptions = computed(() =>
  methods.value.map(method => ({
    value: method,
    label: t(`FINANCIAL.METHODS.${method}`),
  }))
);
const brandOptions = computed(() =>
  CARD_BRANDS.map(brand => ({
    value: brand,
    label: t(`FINANCIAL.BRANDS.${brand}`),
  }))
);
const isCard = computed(() => CARD_METHODS.includes(form.value.payment_method));
const today = () => new Date().toISOString().slice(0, 10);

const resetForm = () => {
  form.value = {
    amount: selected.value
      ? (selected.value.remaining_cents / 100).toFixed(2)
      : '',
    payment_method:
      invoice.value?.payer_kind === 'insurer' ? 'insurance' : methods.value[0],
    card_brand: 'visa',
    paid_on: today(),
    notes: '',
  };
};

const pickInstallment = () => {
  const preferred = installments.value.find(
    item => item.id === props.installmentId && item.remaining_cents > 0
  );
  const firstOpen = installments.value.find(item => item.remaining_cents > 0);
  selectedId.value = (preferred || firstOpen || installments.value[0])?.id;
};

const load = async () => {
  loading.value = true;
  try {
    const { data } = await ReceivablesAPI.showInvoice(props.invoiceId);
    invoice.value = data.payload;
    const { data: methodData } = await ClinicUnitRecordsAPI.list(
      invoice.value.clinic_unit_id,
      'private_payment_methods'
    );
    unitMethods.value = methodData.payload
      .filter(item => item.active !== false)
      .map(item => item.payment_method);
    pickInstallment();
    resetForm();
  } finally {
    loading.value = false;
  }
};

watch(() => props.invoiceId, load, { immediate: true });
watch(selectedId, resetForm);

const errorMessage = (e, fallback) => e?.response?.data?.error || fallback;

const applyInvoice = payload => {
  invoice.value = payload;
  if (!selected.value) pickInstallment();
  resetForm();
  emit('changed');
};

const registerPayment = async () => {
  saving.value = true;
  try {
    const { data } = await ReceivablesAPI.registerPayment(selectedId.value, {
      amount_cents: parseReaisToCents(form.value.amount),
      payment_method: form.value.payment_method,
      card_brand: isCard.value ? form.value.card_brand : undefined,
      paid_on: form.value.paid_on,
      notes: form.value.notes || undefined,
    });
    applyInvoice(data.payload);
    useAlert(t('FINANCIAL.PAYMENT.SAVED'));
  } catch (e) {
    useAlert(errorMessage(e, t('FINANCIAL.PAYMENT.ERROR')));
  } finally {
    saving.value = false;
  }
};

const askReason = target => {
  reasonTarget.value = target;
  reasonDialog.value.open();
};

const confirmReason = async reason => {
  saving.value = true;
  try {
    const { data } =
      reasonTarget.value === 'invoice'
        ? await ReceivablesAPI.cancelInvoice(invoice.value.id, reason)
        : await ReceivablesAPI.cancelPayment(reasonTarget.value, reason);
    applyInvoice(data.payload);
    reasonDialog.value.close();
    useAlert(t('FINANCIAL.REASON.DONE'));
  } catch (e) {
    useAlert(errorMessage(e, t('FINANCIAL.REASON.ERROR')));
  } finally {
    saving.value = false;
  }
};

const hasActivePayments = computed(() =>
  installments.value.some(item => item.payments.some(p => !p.canceled))
);
</script>

<template>
  <aside
    class="flex flex-col w-full gap-4 p-5 overflow-y-auto border-l md:w-96 shrink-0 border-n-weak bg-n-solid-2"
  >
    <Spinner v-if="loading && !invoice" class="self-center" />
    <template v-else-if="invoice">
      <div class="flex items-start justify-between gap-2">
        <div class="min-w-0">
          <h2 class="m-0 text-lg font-semibold text-n-slate-12">
            {{
              payable
                ? t('FINANCIAL.PAYMENT.TITLE')
                : t('FINANCIAL.DRAWER.TITLE')
            }}
          </h2>
          <p class="m-0 text-sm text-n-slate-11">
            {{ invoice.payer_name }} · {{ sourceText(t, invoice) }}
            <template v-if="selected">
              ·
              {{
                t('FINANCIAL.DRAWER.INSTALLMENT', {
                  number: selected.number,
                  count: installments.length,
                })
              }}
            </template>
          </p>
        </div>
        <Button
          icon="i-lucide-x"
          variant="ghost"
          color="slate"
          size="sm"
          :aria-label="t('FINANCIAL.DRAWER.CLOSE')"
          @click="emit('close')"
        />
      </div>

      <p
        v-if="invoice.status === 'canceled'"
        class="px-3 py-2 m-0 text-sm rounded-lg bg-n-ruby-3 text-n-ruby-11"
      >
        {{ t('FINANCIAL.DRAWER.CANCELED', { reason: invoice.cancel_reason }) }}
      </p>

      <form
        v-if="payable"
        class="flex flex-col gap-3"
        @submit.prevent="registerPayment"
      >
        <p class="m-0 text-xs text-n-slate-11">
          {{
            t('FINANCIAL.DRAWER.LEFT', {
              amount: formatCents(selected.remaining_cents),
            })
          }}
        </p>
        <Input v-model="form.amount" :label="t('FINANCIAL.PAYMENT.AMOUNT')" />
        <label class="flex flex-col gap-1 text-sm text-n-slate-12">
          {{ t('FINANCIAL.PAYMENT.METHOD') }}
          <Select
            v-model="form.payment_method"
            :options="methodOptions"
            :class="SELECT_CLASS"
          />
        </label>
        <div class="grid grid-cols-2 gap-3">
          <Input
            v-model="form.paid_on"
            type="date"
            :label="t('FINANCIAL.PAYMENT.DATE')"
          />
          <label
            v-if="isCard"
            class="flex flex-col gap-1 text-sm text-n-slate-12"
          >
            {{ t('FINANCIAL.PAYMENT.BRAND') }}
            <Select
              v-model="form.card_brand"
              :options="brandOptions"
              :class="SELECT_CLASS"
            />
          </label>
        </div>
        <Input v-model="form.notes" :label="t('FINANCIAL.PAYMENT.NOTES')" />
        <Button
          type="submit"
          color="teal"
          :label="t('FINANCIAL.PAYMENT.CONFIRM')"
          :is-loading="saving"
          :disabled="parseReaisToCents(form.amount) <= 0"
        />
      </form>

      <section class="flex flex-col gap-2">
        <h3 class="m-0 text-sm font-medium text-n-slate-12">
          {{ t('FINANCIAL.DRAWER.INSTALLMENTS') }}
        </h3>
        <div
          v-for="item in installments"
          :key="item.id"
          class="flex flex-col gap-1 px-3 py-2 rounded-lg outline outline-1"
          :class="item.id === selectedId ? 'outline-n-brand' : 'outline-n-weak'"
        >
          <button
            type="button"
            class="flex items-center justify-between gap-2 p-0 text-sm text-left"
            @click="selectedId = item.id"
          >
            <span class="text-n-slate-12">
              {{ item.number }}/{{ installments.length }} ·
              {{ formatDate(item.due_on) }}
            </span>
            <span class="flex items-center gap-2">
              <span class="font-medium text-n-slate-12">
                {{ formatCents(item.amount_cents) }}
              </span>
              <span
                class="px-2 text-xs leading-5 rounded"
                :class="STATUS_CLASSES[item.status]"
              >
                {{ t(`FINANCIAL.STATUS.${item.status}`) }}
              </span>
            </span>
          </button>
          <span
            v-for="payment in item.payments"
            :key="payment.id"
            class="flex items-center justify-between gap-2 text-xs text-n-slate-11"
          >
            <span :class="payment.canceled ? 'line-through' : ''">
              {{ formatDate(payment.paid_on) }} ·
              {{ t(`FINANCIAL.METHODS.${payment.payment_method}`) }}
              <template v-if="payment.card_brand">
                ({{ t(`FINANCIAL.BRANDS.${payment.card_brand}`) }})
              </template>
              · {{ formatCents(payment.amount_cents) }}
            </span>
            <span v-if="payment.canceled" class="text-n-ruby-11">
              {{
                t('FINANCIAL.DRAWER.REFUNDED', {
                  reason: payment.cancel_reason,
                })
              }}
            </span>
            <Button
              v-else
              :label="t('FINANCIAL.DRAWER.REFUND')"
              variant="link"
              color="ruby"
              size="xs"
              @click="askReason(payment.id)"
            />
          </span>
        </div>
      </section>

      <section class="flex flex-col gap-1">
        <h3 class="m-0 text-sm font-medium text-n-slate-12">
          {{ t('FINANCIAL.DRAWER.ITEMS') }}
        </h3>
        <div
          v-for="item in invoice.items"
          :key="item.id"
          class="flex justify-between gap-2 text-sm text-n-slate-11"
        >
          <span>{{ item.description }}</span>
          <span>{{ formatCents(item.amount_cents) }}</span>
        </div>
      </section>

      <Button
        v-if="invoice.status !== 'canceled'"
        :label="t('FINANCIAL.DRAWER.CANCEL_INVOICE')"
        variant="ghost"
        color="ruby"
        size="sm"
        class="self-start"
        :disabled="hasActivePayments"
        @click="askReason('invoice')"
      />
    </template>
    <ReasonDialog
      ref="reasonDialog"
      :title="
        reasonTarget === 'invoice'
          ? t('FINANCIAL.REASON.CANCEL_TITLE')
          : t('FINANCIAL.REASON.REFUND_TITLE')
      "
      :is-loading="saving"
      @confirm="confirmReason"
    />
  </aside>
</template>
