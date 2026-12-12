<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import SearchAPI from 'dashboard/api/search';

// `inboxIds`: only conversations from these inboxes are offered (null = any inbox).
const props = defineProps({
  inboxIds: { type: Array, default: null },
  isLoading: { type: Boolean, default: false },
});

const emit = defineEmits(['confirm']);

const { t } = useI18n();
const dialogRef = ref(null);
const query = ref('');
const results = ref([]);
const searching = ref(false);
const selected = ref(null);

const conversations = computed(() =>
  props.inboxIds
    ? results.value.filter(item => props.inboxIds.includes(item.inbox?.id))
    : results.value
);

const search = useDebounceFn(async term => {
  if (!term.trim()) {
    results.value = [];
    return;
  }
  searching.value = true;
  try {
    const { data } = await SearchAPI.conversations({ q: term });
    results.value = data.payload?.conversations || [];
  } finally {
    searching.value = false;
  }
}, 300);

watch(query, term => {
  selected.value = null;
  search(term);
});

const open = () => {
  query.value = '';
  results.value = [];
  selected.value = null;
  dialogRef.value.open();
};

defineExpose({ open, close: () => dialogRef.value.close() });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('FLOW_EDITOR.TEST.TITLE')"
    :description="t('FLOW_EDITOR.TEST.DESCRIPTION')"
    :confirm-button-label="t('FLOW_EDITOR.TEST.CONFIRM')"
    :disable-confirm-button="!selected"
    :is-loading="isLoading"
    @confirm="emit('confirm', selected)"
  >
    <div class="flex flex-col gap-3">
      <Input
        v-model="query"
        autofocus
        :placeholder="t('FLOW_EDITOR.TEST.SEARCH')"
      />
      <p v-if="searching" class="mb-0 text-sm text-n-slate-11">
        {{ t('FLOW_EDITOR.TEST.SEARCHING') }}
      </p>
      <p
        v-else-if="query.trim() && !conversations.length"
        class="mb-0 text-sm text-n-slate-11"
      >
        {{ t('FLOW_EDITOR.TEST.EMPTY') }}
      </p>
      <div class="flex flex-col gap-1 overflow-y-auto max-h-72">
        <button
          v-for="conversation in conversations"
          :key="conversation.id"
          type="button"
          class="flex items-center justify-between gap-3 px-3 py-2 rounded-lg text-start"
          :class="
            selected?.id === conversation.id
              ? 'bg-n-brand/10 outline outline-1 outline-n-brand'
              : 'hover:bg-n-alpha-2'
          "
          @click="selected = conversation"
        >
          <span class="flex flex-col min-w-0">
            <span class="text-sm font-medium truncate text-n-slate-12">
              {{
                conversation.contact?.name || conversation.contact?.phone_number
              }}
            </span>
            <span class="text-xs truncate text-n-slate-11">
              {{ conversation.inbox?.name }}
            </span>
          </span>
          <span class="text-xs text-n-slate-10 shrink-0">
            {{
              t('FLOW_EDITOR.TEST.CONVERSATION_NUMBER', { id: conversation.id })
            }}
          </span>
        </button>
      </div>
    </div>
  </Dialog>
</template>
