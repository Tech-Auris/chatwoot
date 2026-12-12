<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { frontendURL } from 'dashboard/helper/URLHelper';
import {
  billingNotice,
  daysUntilSuspension,
  suspensionDateLabel,
  dayMonth,
  dayBefore,
} from './overdueNotice';

// The fixed billing warning on top of the platform, one at a time, the most
// serious: the license (delinquency ladder, until the suspension), then an
// unpaid token invoice (yellow from day 6, red once the AI is off), then the
// missing payment method for the tokens. It cannot be dismissed: it goes away
// when the payment (or the card) comes in.
//
// Admins and managers pay (or register the card); everyone else shares the
// warning on WhatsApp with whoever pays.
const props = defineProps({
  account: {
    type: Object,
    default: null,
  },
});

const { t } = useI18n();
const { isAdmin, isManager } = useAdmin();
const canPay = computed(() => isAdmin.value || isManager.value);

const notice = computed(() => billingNotice(props.account));

const money = cents =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(
    (cents || 0) / 100
  );

const subscriptionUrl = computed(() =>
  frontendURL(`accounts/${props.account.id}/settings/subscription`)
);

const severe = computed(
  () =>
    notice.value === 'license' ||
    notice.value === 'payment_missing_ai_off' ||
    (notice.value === 'token_overdue' && props.account.token_overdue.ai_off)
);

const message = computed(() => {
  const account = props.account;
  if (notice.value === 'license') {
    const days = daysUntilSuspension(account);
    const date = suspensionDateLabel(account);
    return days <= 1
      ? t('BILLING_OVERDUE.BANNER.SUSPENSION_TOMORROW', { date })
      : t('BILLING_OVERDUE.BANNER.SUSPENSION_IN_DAYS', { days, date });
  }
  if (notice.value === 'token_overdue') {
    const invoice = account.token_overdue;
    if (invoice.ai_off) return t('BILLING_OVERDUE.TOKENS.AI_OFF');
    const params = {
      amount: money(invoice.amount),
      dueOn: dayMonth(invoice.due_on),
      payUntil: dayMonth(dayBefore(invoice.ai_off_on)),
      aiOffOn: dayMonth(invoice.ai_off_on),
    };
    return canPay.value
      ? t('BILLING_OVERDUE.TOKENS.PENDING', params)
      : t('BILLING_OVERDUE.TOKENS.PENDING_SHARE', params);
  }
  if (notice.value === 'payment_missing_ai_off') {
    return t('BILLING_OVERDUE.TOKENS.PAYMENT_MISSING_AI_OFF');
  }
  return t('BILLING_OVERDUE.TOKENS.PAYMENT_MISSING', {
    date: dayMonth(dayBefore(account.token_payment_missing_ai_off_on)),
  });
});

// The license keeps its own link; the tokens pay through the invoice link and
// the payment method is registered in Minha assinatura.
const action = computed(() => {
  const account = props.account;
  if (notice.value === 'license') {
    return account.billing_invoice_url
      ? {
          href: account.billing_invoice_url,
          label: t('BILLING_OVERDUE.PAY_BUTTON'),
        }
      : null;
  }
  const tokenInvoice = notice.value === 'token_overdue';
  if (!canPay.value) {
    const text = tokenInvoice
      ? t('BILLING_OVERDUE.TOKENS.SHARE_TEXT', {
          clinic: account.name,
          amount: money(account.token_overdue.amount),
          aiOffOn: dayMonth(account.token_overdue.ai_off_on),
          url: account.token_overdue.url,
        })
      : t('BILLING_OVERDUE.TOKENS.SHARE_TEXT_CARD', { clinic: account.name });
    return {
      href: `https://wa.me/?text=${encodeURIComponent(text)}`,
      label: t('BILLING_OVERDUE.TOKENS.SHARE'),
      share: true,
    };
  }
  if (tokenInvoice) {
    return account.token_overdue.url
      ? {
          href: account.token_overdue.url,
          label: t('BILLING_OVERDUE.TOKENS.PAY'),
        }
      : null;
  }
  return {
    href: subscriptionUrl.value,
    label: t('BILLING_OVERDUE.TOKENS.REGISTER_CARD'),
    sameTab: true,
  };
});
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <div
    v-if="notice"
    class="flex items-center justify-between gap-4 px-4 py-2 text-sm border-b"
    :class="
      severe
        ? 'bg-n-ruby-3 border-n-ruby-6 text-n-ruby-11'
        : 'bg-n-amber-3 border-n-amber-6 text-n-amber-11'
    "
    data-test-id="billing-overdue-banner"
  >
    <p class="flex items-center gap-2 mb-0">
      <span class="i-lucide-triangle-alert size-4 shrink-0" />
      <span>
        <strong v-if="notice === 'license'" class="font-semibold">
          {{ t('BILLING_OVERDUE.BANNER.TITLE') }}
        </strong>
        {{ message }}
      </span>
    </p>
    <a
      v-if="action"
      :href="action.href"
      :target="action.sameTab ? undefined : '_blank'"
      rel="noopener noreferrer"
      class="px-3 py-1.5 font-medium text-white rounded-lg shrink-0"
      :class="[
        action.share
          ? 'bg-n-teal-9 hover:bg-n-teal-10'
          : severe
            ? 'bg-n-ruby-9 hover:bg-n-ruby-10'
            : 'bg-n-amber-9 hover:bg-n-amber-10',
      ]"
    >
      {{ action.label }}
    </a>
  </div>
</template>
