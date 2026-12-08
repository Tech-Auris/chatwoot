<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';

import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import UpgradePanel from './components/UpgradePanel.vue';
import SubscriptionAPI from 'dashboard/api/subscription';
import { formatDate, formatMoney, formatPeriod } from './helpers';

const { t } = useI18n();

const loading = ref(true);
const subscription = ref(null);
const tokenInvoices = ref([]);
const pending = ref({ invoices: [], renewals: [], orders: [] });
const catalog = ref([]);

const perCycle = amount =>
  t(`SUBSCRIPTION_SETTINGS.PER_CYCLE.${subscription.value.billing_cycle}`, {
    amount: formatMoney(amount),
  });

const hasPending = computed(
  () =>
    pending.value.invoices.length > 0 ||
    pending.value.renewals.length > 0 ||
    pending.value.orders.length > 0
);

const orderSummary = order =>
  order.items.map(item => `${item.quantity}× ${item.name}`).join(', ');

const fetchCatalog = async () => {
  try {
    const { data } = await SubscriptionAPI.catalog();
    catalog.value = data.items;
  } catch {
    catalog.value = [];
  }
};

const fetchSubscription = async () => {
  try {
    const { data } = await SubscriptionAPI.show();
    subscription.value = data.subscription;
    tokenInvoices.value = data.token_invoices;
    pending.value = data.pending;
  } catch {
    useAlert(t('SUBSCRIPTION_SETTINGS.ERRORS.FETCH'));
  }
};

onMounted(async () => {
  await Promise.all([fetchSubscription(), fetchCatalog()]);
  loading.value = false;
});
</script>

<template>
  <SettingsLayout
    :is-loading="loading"
    :loading-message="t('SUBSCRIPTION_SETTINGS.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="t('SUBSCRIPTION_SETTINGS.HEADER.TITLE')"
        :description="t('SUBSCRIPTION_SETTINGS.HEADER.DESCRIPTION')"
      />
    </template>

    <template #body>
      <div class="grid items-start gap-6 lg:grid-cols-2">
        <div class="grid gap-6">
          <section
            class="grid gap-3 p-6 border rounded-xl border-n-weak bg-n-solid-1"
          >
            <h3 class="text-base font-medium text-n-slate-12">
              {{ t('SUBSCRIPTION_SETTINGS.SUMMARY.TITLE') }}
            </h3>
            <p v-if="!subscription" class="text-sm text-n-slate-11">
              {{ t('SUBSCRIPTION_SETTINGS.SUMMARY.EMPTY') }}
            </p>
            <template v-else>
              <div
                class="flex justify-between gap-4 py-2 text-sm border-b border-n-weak"
              >
                <span class="text-n-slate-11">
                  {{ t('SUBSCRIPTION_SETTINGS.SUMMARY.PLAN') }}
                </span>
                <span class="font-medium text-n-slate-12">
                  {{
                    t('SUBSCRIPTION_SETTINGS.SUMMARY.RENEWS', {
                      cycle: t(
                        `SUBSCRIPTION_SETTINGS.CYCLES.${subscription.billing_cycle}`
                      ),
                      date: formatDate(subscription.renews_on),
                    })
                  }}
                </span>
              </div>
              <div
                v-for="item in subscription.items"
                :key="`${item.kind}-${item.name}`"
                class="flex justify-between gap-4 py-2 text-sm border-b border-n-weak"
              >
                <span class="text-n-slate-12">
                  {{
                    t('SUBSCRIPTION_SETTINGS.SUMMARY.ITEM', {
                      name: item.name,
                      quantity: item.quantity,
                    })
                  }}
                </span>
                <span class="text-n-slate-12">
                  {{ perCycle(item.unit_amount * item.quantity) }}
                </span>
              </div>
              <div
                class="flex justify-between gap-4 py-2 text-sm font-medium text-n-slate-12"
              >
                <span>{{ t('SUBSCRIPTION_SETTINGS.SUMMARY.TOTAL') }}</span>
                <span>{{ perCycle(subscription.cycle_amount) }}</span>
              </div>
            </template>

            <p v-if="!hasPending" class="text-sm text-n-slate-11">
              {{ t('SUBSCRIPTION_SETTINGS.PENDING.NONE') }}
            </p>
            <div v-else class="grid gap-2 text-sm">
              <h4 class="font-medium text-n-slate-12">
                {{ t('SUBSCRIPTION_SETTINGS.PENDING.TITLE') }}
              </h4>
              <div
                v-for="invoice in pending.invoices"
                :key="invoice.number"
                class="flex justify-between gap-4 text-n-ruby-11"
              >
                <span>
                  {{
                    t('SUBSCRIPTION_SETTINGS.PENDING.INVOICE', {
                      number: invoice.number,
                      amount: formatMoney(invoice.amount),
                      date: formatDate(invoice.due_date),
                    })
                  }}
                </span>
                <a
                  v-if="invoice.url"
                  :href="invoice.url"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="underline"
                >
                  {{ t('SUBSCRIPTION_SETTINGS.PENDING.PAY') }}
                </a>
              </div>
              <div
                v-for="renewal in pending.renewals"
                :key="renewal.due_on"
                class="flex justify-between gap-4 text-n-amber-11"
              >
                <span>
                  {{
                    t('SUBSCRIPTION_SETTINGS.PENDING.RENEWAL', {
                      date: formatDate(renewal.due_on),
                      amount: formatMoney(renewal.amount),
                    })
                  }}
                </span>
                <a
                  v-if="renewal.url"
                  :href="renewal.url"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="underline"
                >
                  {{ t('SUBSCRIPTION_SETTINGS.PENDING.PAY') }}
                </a>
              </div>
              <div
                v-for="order in pending.orders"
                :key="order.id"
                class="flex justify-between gap-4 text-n-slate-11"
              >
                <span>
                  {{
                    t('SUBSCRIPTION_SETTINGS.PENDING.ORDER', {
                      items: orderSummary(order),
                    })
                  }}
                </span>
                <a
                  v-if="order.asaas_invoice_url"
                  :href="order.asaas_invoice_url"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="underline"
                >
                  {{ t('SUBSCRIPTION_SETTINGS.PENDING.PAY') }}
                </a>
              </div>
            </div>
          </section>

          <section
            class="grid gap-3 p-6 border rounded-xl border-n-weak bg-n-solid-1"
          >
            <h3 class="text-base font-medium text-n-slate-12">
              {{ t('SUBSCRIPTION_SETTINGS.TOKENS.TITLE') }}
            </h3>
            <p v-if="!tokenInvoices.length" class="text-sm text-n-slate-11">
              {{ t('SUBSCRIPTION_SETTINGS.TOKENS.EMPTY') }}
            </p>
            <table v-else class="w-full text-sm text-left">
              <thead class="text-n-slate-11">
                <tr class="border-b border-n-weak">
                  <th class="py-2 font-medium">
                    {{ t('SUBSCRIPTION_SETTINGS.TOKENS.MONTH') }}
                  </th>
                  <th class="py-2 font-medium">
                    {{ t('SUBSCRIPTION_SETTINGS.TOKENS.MESSAGES') }}
                  </th>
                  <th class="py-2 font-medium">
                    {{ t('SUBSCRIPTION_SETTINGS.TOKENS.AMOUNT') }}
                  </th>
                  <th class="py-2 font-medium">
                    {{ t('SUBSCRIPTION_SETTINGS.TOKENS.STATUS') }}
                  </th>
                </tr>
              </thead>
              <tbody class="text-n-slate-12">
                <tr
                  v-for="invoice in tokenInvoices"
                  :key="`${invoice.period}-${invoice.amount}`"
                  class="border-b border-n-weak"
                >
                  <td class="py-2">{{ formatPeriod(invoice.period) }}</td>
                  <td class="py-2">
                    {{ invoice.messages.toLocaleString('pt-BR') }}
                  </td>
                  <td class="py-2">{{ formatMoney(invoice.amount) }}</td>
                  <td class="py-2">
                    {{
                      t(
                        `SUBSCRIPTION_SETTINGS.TOKENS.STATUSES.${invoice.status}`,
                        invoice.status
                      )
                    }}
                  </td>
                </tr>
              </tbody>
            </table>
          </section>
        </div>

        <UpgradePanel
          v-if="subscription"
          :subscription="subscription"
          :catalog="catalog"
          @paid="fetchSubscription"
        />
      </div>
    </template>
  </SettingsLayout>
</template>
