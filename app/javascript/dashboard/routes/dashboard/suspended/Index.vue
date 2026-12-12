<script setup>
import EmptyState from 'dashboard/components/widgets/EmptyState.vue';
import { computed, onMounted } from 'vue';
import { useRoute } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { isBillingOverdue } from 'dashboard/components-next/billing/overdueNotice';

const route = useRoute();
const currentUser = useMapGetter('getCurrentUser');

// Suspended by the delinquency ladder: the reason and the way to pay (the
// renewal page, when the license expired unpaid).
const overdueAccount = computed(() => {
  const account = (currentUser.value?.accounts || []).find(
    ({ id }) => id === Number(route.params.accountId)
  );
  return isBillingOverdue(account) ? account : null;
});

const toggleSupportWidgetVisibility = () => {
  if (window.$chatwoot) {
    window.$chatwoot.toggleBubbleVisibility('show');
  }
};

const setupListenerForWidgetEvent = () => {
  window.addEventListener('chatwoot:on-message', () => {
    toggleSupportWidgetVisibility();
  });
};

onMounted(() => {
  toggleSupportWidgetVisibility();
  setupListenerForWidgetEvent();
});
</script>

<template>
  <div class="items-center bg-n-slate-2 flex justify-center h-full w-full">
    <EmptyState
      v-if="overdueAccount"
      :title="$t('BILLING_OVERDUE.SUSPENDED.TITLE')"
      :message="$t('BILLING_OVERDUE.SUSPENDED.MESSAGE')"
    >
      <div
        v-if="overdueAccount.renewal_url || overdueAccount.billing_invoice_url"
        class="flex justify-center"
      >
        <a
          :href="
            overdueAccount.renewal_url || overdueAccount.billing_invoice_url
          "
          target="_blank"
          rel="noopener noreferrer"
          class="px-4 py-2 text-sm font-medium text-white rounded-lg bg-n-ruby-9 hover:bg-n-ruby-10"
        >
          {{
            overdueAccount.renewal_url
              ? $t('BILLING_OVERDUE.RENEWAL.RENEW')
              : $t('BILLING_OVERDUE.PAY_BUTTON')
          }}
        </a>
      </div>
    </EmptyState>
    <EmptyState
      v-else
      :title="$t('APP_GLOBAL.ACCOUNT_SUSPENDED.TITLE')"
      :message="$t('APP_GLOBAL.ACCOUNT_SUSPENDED.MESSAGE')"
    />
  </div>
</template>
