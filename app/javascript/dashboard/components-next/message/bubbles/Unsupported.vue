<script setup>
import { computed } from 'vue';
import { useMessageContext } from '../provider.js';
import { useInbox } from 'dashboard/composables/useInbox';
import BaseBubble from './Base.vue';
import { MESSAGE_TYPES } from '../constants';

const { inboxId, contentAttributes, messageType } = useMessageContext();

const {
  isAFacebookInbox,
  isAnInstagramChannel,
  isATiktokChannel,
  isAWhatsAppChannel,
} = useInbox(inboxId.value);

const unsupportedMessageKey = computed(() => {
  if (contentAttributes.value?.isViewOnce)
    return 'CONVERSATION.VIEW_ONCE_MESSAGE_WHATSAPP';
  if (isAFacebookInbox.value)
    return 'CONVERSATION.UNSUPPORTED_MESSAGE_FACEBOOK';
  if (isAnInstagramChannel.value)
    return 'CONVERSATION.UNSUPPORTED_MESSAGE_INSTAGRAM';
  if (isATiktokChannel.value) return 'CONVERSATION.UNSUPPORTED_MESSAGE_TIKTOK';
  if (isAWhatsAppChannel.value)
    return 'CONVERSATION.UNSUPPORTED_MESSAGE_WHATSAPP';
  return 'CONVERSATION.UNSUPPORTED_MESSAGE';
});

// Meta's reason for not delivering the content (e.g. "131051 - Message type unknown").
// Older messages kept it in externalError.
const unsupportedReason = computed(() => {
  const reason = contentAttributes.value?.unsupportedReason;
  if (reason) {
    return [reason.code, reason.title, reason.details]
      .filter(Boolean)
      .join(' - ');
  }
  if (messageType.value === MESSAGE_TYPES.INCOMING) {
    return contentAttributes.value?.externalError || '';
  }
  return '';
});
</script>

<template>
  <BaseBubble class="px-4 py-3 text-sm" data-bubble-name="unsupported">
    <p>{{ $t(unsupportedMessageKey) }}</p>
    <p v-if="unsupportedReason" class="mt-1 text-xs text-n-slate-11">
      {{
        $t('CONVERSATION.UNSUPPORTED_MESSAGE_REASON', {
          reason: unsupportedReason,
        })
      }}
    </p>
  </BaseBubble>
</template>
