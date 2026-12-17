<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import QRCode from 'qrcode';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import Button from 'dashboard/components-next/button/Button.vue';
import SubscriptionAPI from 'dashboard/api/subscription';
import { formatDate, formatMoney, localToday, orderLines } from '../helpers';

const props = defineProps({
  subscription: { type: Object, required: true },
  catalog: { type: Array, default: () => [] },
});

const emit = defineEmits(['paid']);

const { t } = useI18n();

const POLL_INTERVAL = 5000;

// Recurring and one-off items are paid apart: picking one kind clears the
// other.
const quantities = ref({});
const oneOffPriceId = ref(null);
const preview = ref(null);
const paymentMethod = ref('pix');
const installments = ref(1);
const submitting = ref(false);
const order = ref(null);
const pixQrCode = ref('');
let pollTimer = null;

const recurringItems = computed(() =>
  props.catalog.filter(item => item.kind === 'recurring')
);
const oneOffItems = computed(() =>
  props.catalog.filter(item => item.kind === 'one_off')
);

const kind = computed(() => (oneOffPriceId.value ? 'one_off' : 'recurring'));
const lines = computed(() =>
  oneOffPriceId.value
    ? [{ price_id: oneOffPriceId.value, quantity: 1 }]
    : orderLines(quantities.value)
);
const selectedItems = computed(() =>
  lines.value.map(line => ({
    ...props.catalog.find(item => item.stripe_price_id === line.price_id),
    quantity: line.quantity,
  }))
);
const selectionLabel = computed(() =>
  selectedItems.value.map(item => `${item.quantity}× ${item.name}`).join(', ')
);

// "1× Profissional adicional, de 10/12/2026 a 15/11/2027 (11 meses)"
const summaryLine = computed(() => {
  if (kind.value === 'one_off' || preview.value.stripe_recurring) {
    return selectionLabel.value;
  }
  return t('SUBSCRIPTION_SETTINGS.UPGRADE.SUMMARY', {
    items: selectionLabel.value,
    from: formatDate(localToday()),
    to: formatDate(preview.value.renews_on),
    months: t(
      'SUBSCRIPTION_SETTINGS.UPGRADE.MONTHS',
      { count: preview.value.months_remaining },
      preview.value.months_remaining
    ),
  });
});

const perCycle = amount =>
  t(`SUBSCRIPTION_SETTINGS.PER_CYCLE.${props.subscription.billing_cycle}`, {
    amount: formatMoney(amount),
  });

const installmentOptions = computed(() =>
  Array.from({ length: preview.value?.max_installments || 1 }, (_, i) => i + 1)
);
const installmentAmount = count =>
  formatMoney(Math.round(preview.value.amount / count));

const fetchPreview = useDebounceFn(async () => {
  if (!lines.value.length) {
    preview.value = null;
    return;
  }
  try {
    const { data } = await SubscriptionAPI.preview({
      kind: kind.value,
      items: lines.value,
    });
    preview.value = data;
    installments.value = data.max_installments;
  } catch (error) {
    preview.value = null;
    useAlert(
      error?.response?.data?.error || t('SUBSCRIPTION_SETTINGS.ERRORS.ORDER')
    );
  }
}, 300);

watch(lines, fetchPreview, { deep: true });

const changeQuantity = (priceId, delta) => {
  oneOffPriceId.value = null;
  const next = Math.max((quantities.value[priceId] || 0) + delta, 0);
  quantities.value = { ...quantities.value, [priceId]: next };
};

const hireOneOff = priceId => {
  quantities.value = {};
  oneOffPriceId.value = priceId;
};

const stopPolling = () => {
  clearInterval(pollTimer);
  pollTimer = null;
};

const reset = () => {
  stopPolling();
  order.value = null;
  pixQrCode.value = '';
  quantities.value = {};
  oneOffPriceId.value = null;
};

const finish = () => {
  useAlert(t('SUBSCRIPTION_SETTINGS.PAYMENT.PAID'));
  reset();
  emit('paid');
};

const pollOrder = () => {
  pollTimer = setInterval(async () => {
    const { data } = await SubscriptionAPI.order(order.value.id);
    if (data.status === 'paid') finish();
  }, POLL_INTERVAL);
};

const openCardPayment = () => {
  window.open(order.value.asaas_invoice_url, '_blank', 'noopener');
};

const pay = async () => {
  submitting.value = true;
  try {
    const { data } = await SubscriptionAPI.createOrder({
      kind: kind.value,
      items: lines.value,
      payment_method: paymentMethod.value,
      installments: installments.value,
    });
    if (data.status === 'paid') {
      finish();
      return;
    }
    order.value = data;
    if (data.inter_pix_payload) {
      pixQrCode.value = await QRCode.toDataURL(data.inter_pix_payload, {
        width: 224,
        margin: 1,
      });
    } else if (data.asaas_invoice_url) {
      openCardPayment();
    }
    pollOrder();
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('SUBSCRIPTION_SETTINGS.ERRORS.ORDER')
    );
  } finally {
    submitting.value = false;
  }
};

const copyPix = async () => {
  await copyTextToClipboard(order.value.inter_pix_payload);
  useAlert(t('SUBSCRIPTION_SETTINGS.PAYMENT.COPIED'));
};

onBeforeUnmount(stopPolling);
</script>

<template>
  <section
    class="grid gap-4 p-6 border rounded-card border-n-weak bg-n-solid-1 shadow-card"
  >
    <h3 class="mb-0 font-display text-base font-bold text-n-slate-12">
      {{ t('SUBSCRIPTION_SETTINGS.UPGRADE.TITLE') }}
    </h3>

    <div v-if="order" class="grid gap-3 text-sm text-n-slate-12">
      <template v-if="order.inter_pix_payload">
        <h4 class="font-medium">
          {{ t('SUBSCRIPTION_SETTINGS.PAYMENT.PIX_TITLE') }}
        </h4>
        <p class="text-n-slate-11">
          {{ t('SUBSCRIPTION_SETTINGS.PAYMENT.PIX_HELP') }}
        </p>
        <img
          v-if="pixQrCode"
          :src="pixQrCode"
          alt="PIX QR Code"
          class="rounded-lg size-56"
        />
        <p class="font-medium">{{ formatMoney(order.charge_amount) }}</p>
        <Button
          icon="i-lucide-copy"
          :label="t('SUBSCRIPTION_SETTINGS.PAYMENT.COPY')"
          class="w-fit"
          @click="copyPix"
        />
      </template>
      <template v-else>
        <h4 class="font-medium">
          {{ t('SUBSCRIPTION_SETTINGS.PAYMENT.CARD_TITLE') }}
        </h4>
        <p class="text-n-slate-11">
          {{ t('SUBSCRIPTION_SETTINGS.PAYMENT.CARD_HELP') }}
        </p>
        <Button
          icon="i-lucide-external-link"
          :label="t('SUBSCRIPTION_SETTINGS.PAYMENT.OPEN_CARD')"
          class="w-fit"
          @click="openCardPayment"
        />
      </template>
      <p class="flex items-center gap-2 text-n-slate-11">
        <span class="i-lucide-loader-circle animate-spin" />
        {{ t('SUBSCRIPTION_SETTINGS.PAYMENT.WAITING') }}
      </p>
      <Button
        variant="ghost"
        color="slate"
        :label="t('SUBSCRIPTION_SETTINGS.PAYMENT.BACK')"
        class="w-fit"
        @click="reset"
      />
    </div>

    <template v-else>
      <p v-if="!catalog.length" class="text-sm text-n-slate-11">
        {{ t('SUBSCRIPTION_SETTINGS.UPGRADE.EMPTY') }}
      </p>

      <div v-if="recurringItems.length" class="grid gap-1">
        <h4 class="text-sm font-medium text-n-slate-11">
          {{ t('SUBSCRIPTION_SETTINGS.UPGRADE.RECURRING_TITLE') }}
        </h4>
        <div
          v-for="item in recurringItems"
          :key="item.stripe_price_id"
          class="flex items-center justify-between gap-4 py-2 text-sm border-b border-n-weak"
        >
          <span class="text-n-slate-12">
            {{ item.name }} · {{ perCycle(item.unit_amount) }}
          </span>
          <div class="flex items-center gap-2">
            <Button
              icon="i-lucide-minus"
              size="sm"
              variant="outline"
              color="slate"
              :aria-label="t('SUBSCRIPTION_SETTINGS.UPGRADE.DECREASE')"
              :disabled="!quantities[item.stripe_price_id]"
              @click="changeQuantity(item.stripe_price_id, -1)"
            />
            <span class="w-6 text-center text-n-slate-12">
              {{ quantities[item.stripe_price_id] || 0 }}
            </span>
            <Button
              icon="i-lucide-plus"
              size="sm"
              variant="outline"
              color="slate"
              :aria-label="t('SUBSCRIPTION_SETTINGS.UPGRADE.INCREASE')"
              @click="changeQuantity(item.stripe_price_id, 1)"
            />
          </div>
        </div>
      </div>

      <div v-if="oneOffItems.length" class="grid gap-1">
        <h4 class="text-sm font-medium text-n-slate-11">
          {{ t('SUBSCRIPTION_SETTINGS.UPGRADE.ONE_OFF_TITLE') }}
        </h4>
        <div
          v-for="item in oneOffItems"
          :key="item.stripe_price_id"
          class="flex items-center justify-between gap-4 py-2 text-sm border-b border-n-weak"
        >
          <span class="text-n-slate-12">
            {{ item.name }} · {{ formatMoney(item.unit_amount) }}
          </span>
          <Button
            size="sm"
            :variant="
              oneOffPriceId === item.stripe_price_id ? 'solid' : 'outline'
            "
            :label="t('SUBSCRIPTION_SETTINGS.UPGRADE.HIRE')"
            @click="hireOneOff(item.stripe_price_id)"
          />
        </div>
      </div>

      <div
        v-if="preview"
        class="grid gap-3 p-4 text-sm rounded-lg bg-n-alpha-1 text-n-slate-12"
      >
        <div class="flex justify-between gap-4 pb-2 border-b border-n-weak">
          <span>{{ summaryLine }}</span>
          <span class="font-medium">{{ formatMoney(preview.amount) }}</span>
        </div>

        <p v-if="preview.stripe_recurring" class="text-n-slate-11">
          {{
            t('SUBSCRIPTION_SETTINGS.UPGRADE.STRIPE_NOTE', {
              amount: formatMoney(preview.amount),
            })
          }}
        </p>
        <template v-else>
          <label class="flex items-center gap-2 cursor-pointer">
            <input v-model="paymentMethod" type="radio" value="pix" />
            <span>
              <strong>
                {{
                  t('SUBSCRIPTION_SETTINGS.UPGRADE.PIX', {
                    amount: formatMoney(preview.pix_amount),
                  })
                }}
              </strong>
              <span
                v-if="preview.pix_amount < preview.amount"
                class="text-n-slate-11"
              >
                {{ t('SUBSCRIPTION_SETTINGS.UPGRADE.PIX_DISCOUNT') }}
              </span>
            </span>
          </label>
          <label class="flex items-center gap-2 cursor-pointer">
            <input v-model="paymentMethod" type="radio" value="card" />
            <span>
              {{
                t('SUBSCRIPTION_SETTINGS.UPGRADE.CARD', {
                  count: preview.max_installments,
                  amount: installmentAmount(preview.max_installments),
                })
              }}
            </span>
          </label>
          <select
            v-if="paymentMethod === 'card' && preview.max_installments > 1"
            v-model="installments"
            class="!w-auto !mb-0 bg-n-surface-1 outline outline-1 outline-n-strong rounded-control pl-3 pr-9 h-10 text-sm text-n-slate-12"
          >
            <option
              v-for="count in installmentOptions"
              :key="count"
              :value="count"
            >
              {{
                t('SUBSCRIPTION_SETTINGS.UPGRADE.INSTALLMENT_OPTION', {
                  count,
                  amount: installmentAmount(count),
                })
              }}
            </option>
          </select>
          <p v-if="kind === 'recurring'" class="text-n-slate-11">
            {{
              t('SUBSCRIPTION_SETTINGS.UPGRADE.RENEWAL_NOTE', {
                date: formatDate(preview.renews_on),
              })
            }}
          </p>
        </template>

        <Button
          :label="
            preview.stripe_recurring
              ? t('SUBSCRIPTION_SETTINGS.UPGRADE.CONFIRM')
              : t('SUBSCRIPTION_SETTINGS.UPGRADE.PAY')
          "
          :is-loading="submitting"
          :disabled="submitting"
          class="w-fit"
          @click="pay"
        />
      </div>
    </template>
  </section>
</template>
