<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// How the patient sees a menu (or a template with buttons): WhatsApp API
// oficial with buttons or a list, and the numbered text of the other channels.
const props = defineProps({
  content: { type: String, default: '' },
  options: { type: Array, default: () => [] },
  interactiveType: { type: String, default: 'button' },
  listButtonText: { type: String, default: '' },
  footer: { type: String, default: '' },
});

const { t } = useI18n();

const titles = computed(() =>
  props.options.map(
    (option, index) =>
      option.title || t('FLOW_BLOCKS.PREVIEW.OPTION', { number: index + 1 })
  )
);

const bodyText = computed(
  () => props.content || t('FLOW_BLOCKS.PREVIEW.EMPTY_CONTENT')
);

const numberedText = computed(() =>
  titles.value.map((title, index) => `${index + 1} - ${title}`).join('\n')
);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div class="flex flex-col gap-2 p-3 rounded-xl bg-n-alpha-1">
      <span class="text-xs font-medium text-n-slate-11">
        {{ t('FLOW_BLOCKS.PREVIEW.WHATSAPP_OFFICIAL') }}
      </span>
      <div class="flex flex-col gap-1 max-w-64">
        <div
          class="px-3 py-2 text-sm whitespace-pre-wrap break-words rounded-lg bg-n-solid-1 text-n-slate-12"
        >
          {{ bodyText }}
        </div>
        <template v-if="interactiveType === 'button'">
          <div
            v-for="(title, index) in titles"
            :key="index"
            class="px-3 py-1.5 text-sm text-center truncate rounded-lg bg-n-solid-1 text-n-blue-11"
            data-test="preview-button"
          >
            {{ title }}
          </div>
        </template>
        <template v-else>
          <div
            class="flex items-center justify-center gap-1.5 px-3 py-1.5 text-sm rounded-lg bg-n-solid-1 text-n-blue-11"
            data-test="preview-list-button"
          >
            <Icon icon="i-lucide-list" class="size-3.5" />
            <span class="truncate">{{ listButtonText }}</span>
          </div>
        </template>
      </div>
    </div>
    <div class="flex flex-col gap-2 p-3 rounded-xl bg-n-alpha-1">
      <span class="text-xs font-medium text-n-slate-11">
        {{ t('FLOW_BLOCKS.PREVIEW.OTHER_CHANNELS') }}
      </span>
      <div
        class="px-3 py-2 text-sm whitespace-pre-wrap break-words rounded-lg max-w-64 bg-n-solid-1 text-n-slate-12"
        data-test="preview-numbered"
      >
        <p class="mb-2">{{ bodyText }}</p>
        <p class="mb-2">{{ numberedText }}</p>
        <p v-if="footer" class="mb-0 text-n-slate-11">{{ footer }}</p>
      </div>
    </div>
  </div>
</template>
