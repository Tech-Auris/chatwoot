<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import Button from 'dashboard/components-next/button/Button.vue';
import AudienceConversationLink from './AudienceConversationLink.vue';

// The card of a member of an audience, beside the list: the list stays open
// behind it, and the conversation and the full contact open in a new tab.
const props = defineProps({
  contact: { type: Object, required: true },
});

const emit = defineEmits(['close']);

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const contactHref = computed(
  () =>
    router.resolve({
      name: 'contacts_edit',
      params: {
        accountId: route.params.accountId,
        contactId: props.contact.id,
      },
    }).href
);

const details = computed(() => [
  { label: t('AUDIENCES.SHOW.PANEL.STAGE'), value: props.contact.funnel_stage },
  { label: t('AUDIENCES.SHOW.PANEL.ORIGIN'), value: props.contact.origem },
  {
    label: t('AUDIENCES.SHOW.PANEL.LOSS_REASON'),
    value: props.contact.loss_reason,
  },
]);
</script>

<template>
  <aside
    class="fixed inset-y-0 right-0 z-50 flex flex-col w-full max-w-sm gap-4 p-5 overflow-y-auto border-l shadow-lg bg-n-solid-2 border-n-weak"
  >
    <div class="flex items-start justify-between gap-2">
      <div>
        <p class="mb-0 text-base font-medium text-n-slate-12">
          {{ contact.name }}
        </p>
        <p class="mb-0 text-sm text-n-slate-11">
          {{ contact.phone_number || '—' }}
        </p>
      </div>
      <Button
        icon="i-lucide-x"
        variant="ghost"
        color="slate"
        size="sm"
        :aria-label="t('AUDIENCES.SHOW.PANEL.CLOSE')"
        @click="emit('close')"
      />
    </div>

    <dl class="flex flex-col gap-2 mb-0 text-sm">
      <div v-for="detail in details" :key="detail.label" class="flex gap-2">
        <dt class="text-n-slate-11">{{ detail.label }}</dt>
        <dd class="mb-0 text-n-slate-12">{{ detail.value || '—' }}</dd>
      </div>
    </dl>

    <div class="flex flex-wrap items-center gap-2">
      <AudienceConversationLink :contact="contact" />
      <a
        :href="contactHref"
        target="_blank"
        rel="noopener noreferrer"
        class="inline-flex items-center h-6 gap-1 px-2 text-xs font-medium whitespace-nowrap rounded-lg bg-n-slate-9/10 text-n-slate-12 hover:bg-n-slate-9/20"
      >
        {{ t('AUDIENCES.SHOW.VIEW_CONTACT') }}
        <span class="i-lucide-external-link size-3" />
      </a>
    </div>

    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('AUDIENCES.SHOW.PANEL.NOTE') }}
    </p>
  </aside>
</template>
