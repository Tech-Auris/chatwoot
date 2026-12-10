<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { metaPaymentUrl, paymentIssue } from 'dashboard/helper/whatsappHealth';
import InboxHealthAPI from 'dashboard/api/inboxHealth';
import NextButton from 'dashboard/components-next/button/Button.vue';

// Meta's payment issue (131042) on an official API number, shown where the
// disconnection warning goes. Admins and managers get the way to fix it on
// Meta and a "Já regularizei" that asks Meta again; agents are told to warn
// the administrator. It never blocks sending.
const props = defineProps({
  inbox: {
    type: Object,
    default: null,
  },
});

const store = useStore();
const { t } = useI18n();
const { isAdmin, isManager } = useAdmin();

const isRechecking = ref(false);

const canManage = computed(() => isAdmin.value || isManager.value);
const hasIssue = computed(() => Boolean(paymentIssue(props.inbox)));

const message = computed(() =>
  canManage.value
    ? t('CONVERSATION.INBOX.WHATSAPP_PAYMENT_ISSUE.MESSAGE')
    : t('CONVERSATION.INBOX.WHATSAPP_PAYMENT_ISSUE.MESSAGE_CONTACT_ADMIN')
);

const openMeta = () => {
  window.open(metaPaymentUrl(props.inbox), '_blank', 'noopener,noreferrer');
};

const recheck = async () => {
  isRechecking.value = true;
  try {
    const { data } = await InboxHealthAPI.recheckPaymentIssue(props.inbox.id);
    const { payment_issue: issue, ...rest } = props.inbox.provider_connection;
    await store.dispatch('inboxes/updateProviderConnection', {
      id: props.inbox.id,
      providerConnection: data.payment_issue
        ? { ...rest, payment_issue: data.payment_issue }
        : rest,
    });
    useAlert(
      data.payment_issue
        ? t('CONVERSATION.INBOX.WHATSAPP_PAYMENT_ISSUE.STILL_PENDING')
        : t('CONVERSATION.INBOX.WHATSAPP_PAYMENT_ISSUE.RESOLVED')
    );
  } catch {
    useAlert(t('CONVERSATION.INBOX.WHATSAPP_PAYMENT_ISSUE.RECHECK_FAILED'));
  } finally {
    isRechecking.value = false;
  }
};
</script>

<template>
  <div
    v-if="hasIssue"
    class="flex flex-wrap items-center justify-center gap-x-4 gap-y-2 px-4 py-3 text-xs rounded-lg bg-n-amber-5 text-n-amber-12"
  >
    <span>{{ message }}</span>
    <div v-if="canManage" class="flex gap-1">
      <NextButton
        xs
        amber
        icon="i-lucide-external-link"
        trailing-icon
        :label="t('CONVERSATION.INBOX.WHATSAPP_PAYMENT_ISSUE.OPEN_META')"
        @click="openMeta"
      />
      <NextButton
        xs
        amber
        faded
        :is-loading="isRechecking"
        :disabled="isRechecking"
        :label="t('CONVERSATION.INBOX.WHATSAPP_PAYMENT_ISSUE.RECHECK')"
        @click="recheck"
      />
    </div>
  </div>
</template>
