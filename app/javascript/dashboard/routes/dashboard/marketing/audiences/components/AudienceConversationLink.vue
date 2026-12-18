<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import Button from 'dashboard/components-next/button/Button.vue';

// The way from a member of an audience to its conversation, opened in a new
// tab so the list keeps its place. The conversation screen still refuses
// whoever cannot see it; the disabled button only says so up front.
const props = defineProps({
  contact: { type: Object, required: true },
});

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const href = computed(
  () =>
    router.resolve({
      name: 'inbox_conversation',
      params: {
        accountId: route.params.accountId,
        conversation_id: props.contact.conversation_display_id,
      },
    }).href
);
</script>

<template>
  <span
    v-if="!contact.conversation_display_id"
    class="text-xs whitespace-nowrap text-n-slate-11"
  >
    {{ t('AUDIENCES.SHOW.NO_CONVERSATION') }}
  </span>
  <span
    v-else-if="!contact.conversation_accessible"
    v-tooltip.top="t('AUDIENCES.SHOW.NO_INBOX_ACCESS')"
    class="inline-flex"
  >
    <Button
      :label="t('AUDIENCES.SHOW.OPEN_CONVERSATION')"
      variant="faded"
      color="slate"
      size="xs"
      disabled
    />
  </span>
  <a
    v-else
    :href="href"
    target="_blank"
    rel="noopener noreferrer"
    class="inline-flex items-center h-6 gap-1 px-2 text-xs font-medium whitespace-nowrap rounded-lg bg-n-blue-9/10 text-n-blue-11 hover:bg-n-blue-9/20"
  >
    {{ t('AUDIENCES.SHOW.OPEN_CONVERSATION') }}
    <span class="i-lucide-external-link size-3" />
  </a>
</template>
