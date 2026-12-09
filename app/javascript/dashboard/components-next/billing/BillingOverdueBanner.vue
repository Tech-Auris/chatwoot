<script setup>
import { computed } from 'vue';
import {
  isBillingOverdue,
  daysUntilSuspension,
  suspensionDateLabel,
} from './overdueNotice';

// The fixed warning of the delinquency ladder, for every user of the account,
// from the failed charge until the suspension. It cannot be dismissed: it
// goes away when the payment brings the account back.
const props = defineProps({
  account: {
    type: Object,
    default: null,
  },
});

const visible = computed(
  () => isBillingOverdue(props.account) && props.account.status !== 'suspended'
);
const days = computed(() => daysUntilSuspension(props.account));
const date = computed(() => suspensionDateLabel(props.account));
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <div
    v-if="visible"
    class="flex items-center justify-between gap-4 px-4 py-2 text-sm border-b bg-n-ruby-3 border-n-ruby-6 text-n-ruby-11"
    data-test-id="billing-overdue-banner"
  >
    <p class="flex items-center gap-2 mb-0">
      <span class="i-lucide-triangle-alert size-4 shrink-0" />
      <span>
        <strong class="font-semibold">
          {{ $t('BILLING_OVERDUE.BANNER.TITLE') }}
        </strong>
        {{
          days <= 1
            ? $t('BILLING_OVERDUE.BANNER.SUSPENSION_TOMORROW', { date })
            : $t('BILLING_OVERDUE.BANNER.SUSPENSION_IN_DAYS', { days, date })
        }}
      </span>
    </p>
    <a
      v-if="account.billing_invoice_url"
      :href="account.billing_invoice_url"
      target="_blank"
      rel="noopener noreferrer"
      class="px-3 py-1.5 font-medium text-white rounded-lg shrink-0 bg-n-ruby-9 hover:bg-n-ruby-10"
    >
      {{ $t('BILLING_OVERDUE.PAY_BUTTON') }}
    </a>
  </div>
</template>
