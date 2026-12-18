<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import SubscriptionAPI from 'dashboard/api/subscription';
import { formatDate, formatMoney, formatPeriod } from '../helpers';

// Minha assinatura → Tokens da IA: the latest token invoice with its usage
// report, due date, AI shutoff date and payment method, the card to register
// or change, and the previous invoices.
const props = defineProps({
  invoices: {
    type: Array,
    default: () => [],
  },
  payment: {
    type: Object,
    default: () => ({ method: 'none' }),
  },
});

const { t } = useI18n();
const openingCard = ref(false);

// Only the invoices kept by the system carry the report.
const current = computed(() => props.invoices.find(invoice => invoice.items));
const history = computed(() =>
  props.invoices.filter(invoice => invoice !== current.value)
);
const isOpen = computed(() => current.value?.status === 'open');
const payUrl = computed(() => current.value?.boleto_url || current.value?.url);

const methodLabel = computed(() => {
  const { method, card } = props.payment;
  if (method === 'card') {
    return card
      ? t('SUBSCRIPTION_SETTINGS.TOKENS.METHODS.card', { card })
      : t('SUBSCRIPTION_SETTINGS.TOKENS.METHODS.card_unknown');
  }
  return t(`SUBSCRIPTION_SETTINGS.TOKENS.METHODS.${method}`);
});

const dayBefore = isoDate => {
  const [year, month, day] = isoDate.split('-').map(Number);
  const date = new Date(year, month - 1, day - 1);
  return `${String(date.getDate()).padStart(2, '0')}/${String(date.getMonth() + 1).padStart(2, '0')}/${date.getFullYear()}`;
};

const registerCard = async () => {
  openingCard.value = true;
  try {
    const { data } = await SubscriptionAPI.tokenCard();
    window.location.href = data.url;
  } catch (error) {
    useAlert(
      error.response?.data?.error || t('SUBSCRIPTION_SETTINGS.ERRORS.FETCH')
    );
    openingCard.value = false;
  }
};
</script>

<template>
  <section
    class="grid gap-3 p-6 border rounded-card border-n-weak bg-n-solid-1 shadow-card"
  >
    <h3 class="mb-0 font-display text-base font-bold text-n-slate-12">
      {{ t('SUBSCRIPTION_SETTINGS.TOKENS.TITLE') }}
    </h3>

    <p
      v-if="payment.missing_ai_off_on"
      class="px-3 py-2 text-sm rounded-lg bg-n-amber-3 text-n-amber-11"
    >
      {{
        t('SUBSCRIPTION_SETTINGS.TOKENS.MISSING', {
          date: dayBefore(payment.missing_ai_off_on),
        })
      }}
    </p>

    <template v-if="current">
      <div
        class="flex justify-between gap-4 py-2 text-sm border-b border-n-weak"
      >
        <span class="text-n-slate-12">
          {{
            t('SUBSCRIPTION_SETTINGS.TOKENS.INVOICE', {
              month: formatPeriod(current.period),
            })
          }}
        </span>
        <span class="font-medium text-n-slate-12">
          {{ formatMoney(current.amount) }}
        </span>
      </div>
      <div
        class="flex justify-between gap-4 py-2 text-sm border-b border-n-weak"
      >
        <span class="text-n-slate-11">
          {{ t('SUBSCRIPTION_SETTINGS.TOKENS.DUE_ON') }}
        </span>
        <span class="flex items-center gap-2 text-n-slate-12">
          {{ formatDate(current.due_on) }}
          <span
            v-if="current.overdue"
            class="px-2 py-0.5 text-xs rounded-full bg-n-ruby-3 text-n-ruby-11"
          >
            {{ t('SUBSCRIPTION_SETTINGS.TOKENS.OVERDUE') }}
          </span>
          <span
            v-else
            class="px-2 py-0.5 text-xs rounded-full bg-n-slate-3 text-n-slate-11"
          >
            {{
              t(
                `SUBSCRIPTION_SETTINGS.TOKENS.STATUSES.${current.status}`,
                current.status
              )
            }}
          </span>
        </span>
      </div>
      <div
        v-if="current.overdue"
        class="flex justify-between gap-4 py-2 text-sm border-b border-n-weak"
      >
        <span class="text-n-slate-11">
          {{ t('SUBSCRIPTION_SETTINGS.TOKENS.AI_OFF_ON') }}
        </span>
        <span class="text-n-ruby-11">{{ formatDate(current.ai_off_on) }}</span>
      </div>
    </template>

    <div class="flex justify-between gap-4 py-2 text-sm border-b border-n-weak">
      <span class="text-n-slate-11">
        {{ t('SUBSCRIPTION_SETTINGS.TOKENS.PAYMENT_METHOD') }}
      </span>
      <span class="text-n-slate-12">{{ methodLabel }}</span>
    </div>

    <table v-if="current" class="w-full text-sm text-left">
      <thead class="text-n-slate-11">
        <tr class="border-b border-n-weak">
          <th class="py-2 text-xs font-semibold uppercase tracking-wide">
            {{ t('SUBSCRIPTION_SETTINGS.TOKENS.CATEGORY') }}
          </th>
          <th class="py-2 text-xs font-semibold uppercase tracking-wide">
            {{ t('SUBSCRIPTION_SETTINGS.TOKENS.QUANTITY') }}
          </th>
          <th class="py-2 text-xs font-semibold uppercase tracking-wide">
            {{ t('SUBSCRIPTION_SETTINGS.TOKENS.AMOUNT') }}
          </th>
        </tr>
      </thead>
      <tbody class="text-n-slate-12">
        <tr
          v-for="item in current.items"
          :key="item.category"
          class="border-b border-n-weak"
        >
          <td class="py-2">
            {{ t(`SUBSCRIPTION_SETTINGS.TOKENS.CATEGORIES.${item.category}`) }}
          </td>
          <td class="py-2">{{ item.quantity.toLocaleString('pt-BR') }}</td>
          <td class="py-2">{{ formatMoney(item.amount) }}</td>
        </tr>
      </tbody>
    </table>

    <div class="flex flex-wrap gap-2">
      <a
        v-if="isOpen && payUrl"
        :href="payUrl"
        target="_blank"
        rel="noopener noreferrer"
        class="px-3 py-1.5 text-sm font-medium text-white rounded-lg bg-n-brand hover:opacity-90"
      >
        {{
          current.boleto_url
            ? t('SUBSCRIPTION_SETTINGS.TOKENS.PAY_BOLETO')
            : t('SUBSCRIPTION_SETTINGS.TOKENS.PAY')
        }}
      </a>
      <a
        v-if="current?.url"
        :href="current.url"
        target="_blank"
        rel="noopener noreferrer"
        class="px-3 py-1.5 text-sm font-medium rounded-lg border border-n-weak text-n-slate-12"
      >
        {{ t('SUBSCRIPTION_SETTINGS.TOKENS.VIEW') }}
      </a>
      <button
        type="button"
        class="px-3 py-1.5 text-sm font-medium rounded-lg border border-n-weak text-n-slate-12 disabled:opacity-50"
        :disabled="openingCard"
        @click="registerCard"
      >
        {{
          payment.method === 'card'
            ? t('SUBSCRIPTION_SETTINGS.TOKENS.CHANGE_CARD')
            : t('SUBSCRIPTION_SETTINGS.TOKENS.REGISTER_CARD')
        }}
      </button>
    </div>

    <p v-if="!invoices.length" class="text-sm text-n-slate-11">
      {{ t('SUBSCRIPTION_SETTINGS.TOKENS.EMPTY') }}
    </p>
    <template v-if="history.length">
      <h4 class="mt-2 text-sm font-medium text-n-slate-12">
        {{ t('SUBSCRIPTION_SETTINGS.TOKENS.HISTORY') }}
      </h4>
      <table class="w-full text-sm text-left">
        <thead class="text-n-slate-11">
          <tr class="border-b border-n-weak">
            <th class="py-2 text-xs font-semibold uppercase tracking-wide">
              {{ t('SUBSCRIPTION_SETTINGS.TOKENS.MONTH') }}
            </th>
            <th class="py-2 text-xs font-semibold uppercase tracking-wide">
              {{ t('SUBSCRIPTION_SETTINGS.TOKENS.MESSAGES') }}
            </th>
            <th class="py-2 text-xs font-semibold uppercase tracking-wide">
              {{ t('SUBSCRIPTION_SETTINGS.TOKENS.AMOUNT') }}
            </th>
            <th class="py-2 text-xs font-semibold uppercase tracking-wide">
              {{ t('SUBSCRIPTION_SETTINGS.TOKENS.STATUS') }}
            </th>
          </tr>
        </thead>
        <tbody class="text-n-slate-12">
          <tr
            v-for="invoice in history"
            :key="invoice.id"
            class="border-b border-n-weak"
          >
            <td class="py-2">{{ formatPeriod(invoice.period) }}</td>
            <td class="py-2">
              {{ invoice.messages.toLocaleString('pt-BR') }}
            </td>
            <td class="py-2">{{ formatMoney(invoice.amount) }}</td>
            <td class="py-2">
              <a
                v-if="invoice.url"
                :href="invoice.url"
                target="_blank"
                rel="noopener noreferrer"
                class="underline"
              >
                {{
                  t(
                    `SUBSCRIPTION_SETTINGS.TOKENS.STATUSES.${invoice.status}`,
                    invoice.status
                  )
                }}
              </a>
              <template v-else>
                {{
                  t(
                    `SUBSCRIPTION_SETTINGS.TOKENS.STATUSES.${invoice.status}`,
                    invoice.status
                  )
                }}
              </template>
            </td>
          </tr>
        </tbody>
      </table>
    </template>
  </section>
</template>
