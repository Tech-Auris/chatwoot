<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { frontendURL } from 'dashboard/helper/URLHelper';
import {
  billingNotice,
  daysUntil,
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
//
// An older monthly customer is warned first, in yellow, with the AI still on.
//
// The license renewal is warned from 15 days before the due date: blue until
// 6 days, yellow from 5 to the day before, red once it expired (AI off, access
// ended on the 10th day).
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

// The day the access ends after an expired renewal: the ladder's, or the
// due date plus its 10 days before the ladder starts.
const renewalSuspensionOn = computed(() => {
  const account = props.account;
  if (account.suspension_on) return account.suspension_on;
  const date = new Date(`${account.license_renewal.due_on}T00:00:00`);
  date.setDate(date.getDate() + 10);
  const pad = value => String(value).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
});

const severe = computed(
  () =>
    notice.value === 'license' ||
    notice.value === 'renewal_expired' ||
    notice.value === 'payment_missing_ai_off' ||
    (notice.value === 'token_overdue' && props.account.token_overdue.ai_off)
);

const renewalInfo = computed(
  () =>
    notice.value === 'renewal' &&
    props.account.license_renewal.phase === 'upcoming'
);

const message = computed(() => {
  const account = props.account;
  if (notice.value === 'renewal') {
    const days = daysUntil(account.license_renewal.due_on);
    return days <= 1
      ? t('BILLING_OVERDUE.RENEWAL.DUE_TOMORROW')
      : t('BILLING_OVERDUE.RENEWAL.DUE_IN_DAYS', { days });
  }
  if (notice.value === 'renewal_expired') {
    const date = renewalSuspensionOn.value;
    const days = daysUntil(date);
    return days <= 1
      ? t('BILLING_OVERDUE.RENEWAL.EXPIRED_TOMORROW', { date: dayMonth(date) })
      : t('BILLING_OVERDUE.RENEWAL.EXPIRED', { days, date: dayMonth(date) });
  }
  if (notice.value === 'license') {
    const days = daysUntilSuspension(account);
    const date = suspensionDateLabel(account);
    return days <= 1
      ? t('BILLING_OVERDUE.BANNER.SUSPENSION_TOMORROW', { date })
      : t('BILLING_OVERDUE.BANNER.SUSPENSION_IN_DAYS', { days, date });
  }
  if (notice.value === 'license_warning') {
    const days = daysUntil(account.billing_ai_off_on);
    const date = dayMonth(account.billing_ai_off_on);
    return days <= 1
      ? t('BILLING_OVERDUE.BANNER.AI_OFF_TOMORROW', { date })
      : t('BILLING_OVERDUE.BANNER.AI_OFF_IN_DAYS', { days, date });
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
  if (notice.value === 'renewal' || notice.value === 'renewal_expired') {
    const { url, due_on: dueOn } = account.license_renewal;
    if (canPay.value) {
      return { href: url, label: t('BILLING_OVERDUE.RENEWAL.RENEW') };
    }
    const text = t('BILLING_OVERDUE.RENEWAL.SHARE_TEXT', {
      clinic: account.name,
      date: dayMonth(dueOn),
      url,
    });
    return {
      href: `https://wa.me/?text=${encodeURIComponent(text)}`,
      label: t('BILLING_OVERDUE.TOKENS.SHARE'),
      share: true,
    };
  }
  if (notice.value === 'license' || notice.value === 'license_warning') {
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
        : renewalInfo
          ? 'bg-n-blue-3 border-n-blue-6 text-n-blue-11'
          : 'bg-n-amber-3 border-n-amber-6 text-n-amber-11'
    "
    data-test-id="billing-overdue-banner"
    :data-tone="severe ? 'red' : renewalInfo ? 'blue' : 'yellow'"
  >
    <p class="flex items-center gap-2 mb-0">
      <span class="i-lucide-triangle-alert size-4 shrink-0" />
      <span>
        <strong v-if="notice === 'license'" class="font-semibold">
          {{ t('BILLING_OVERDUE.BANNER.TITLE') }}
        </strong>
        <strong v-else-if="notice === 'license_warning'" class="font-semibold">
          {{ t('BILLING_OVERDUE.BANNER.WARNING_TITLE') }}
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
            : renewalInfo
              ? 'bg-n-blue-9 hover:bg-n-blue-10'
              : 'bg-n-amber-9 hover:bg-n-amber-10',
      ]"
    >
      {{ action.label }}
    </a>
  </div>
</template>
