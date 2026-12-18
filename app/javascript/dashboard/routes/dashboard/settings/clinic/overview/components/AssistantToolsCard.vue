<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import OverviewCard from './OverviewCard.vue';

// "O que a Auris faz nesta clínica": the AI tools on (Super Admin › account tools) and its languages.
const props = defineProps({
  tools: { type: Array, required: true },
  languages: { type: Array, required: true },
});

const { t, te } = useI18n();

const toolText = (tool, field) => {
  const key = `CLINIC_OVERVIEW.TOOLS.CATALOG.${tool.key.toUpperCase()}.${field}`;
  if (te(key)) return t(key);
  return field === 'LABEL' ? tool.name : t('CLINIC_OVERVIEW.TOOLS.UNKNOWN');
};

const languageNames = computed(() =>
  props.languages
    .map(code => {
      const key = `CLINIC_OVERVIEW.LANGUAGES.${code.toLowerCase().split('-')[0].toUpperCase()}`;
      return te(key) ? t(key) : code;
    })
    .join(' · ')
);
</script>

<template>
  <OverviewCard
    icon="i-lucide-bot"
    :title="t('CLINIC_OVERVIEW.TOOLS.TITLE')"
    :description="t('CLINIC_OVERVIEW.TOOLS.COUNT', tools.length)"
    :help="t('CLINIC_OVERVIEW.TOOLS.HELP')"
  >
    <ul v-if="tools.length" class="flex flex-wrap gap-2 m-0 p-0 list-none">
      <li
        v-for="(tool, index) in tools"
        :key="tool.key"
        :data-tour="index ? undefined : 'ferramenta-chip'"
        class="flex items-center gap-1.5 px-2.5 py-1 text-xs rounded-full outline outline-1 outline-n-weak text-n-slate-12"
      >
        <span class="rounded-full size-1.5 bg-n-teal-9" />
        {{ toolText(tool, 'LABEL') }}
        <span
          v-tooltip.top="toolText(tool, 'DETAIL')"
          class="i-lucide-info size-3.5 text-n-slate-10"
        />
      </li>
    </ul>
    <div
      v-if="languageNames"
      class="flex items-center gap-3 pt-3 border-t border-n-weak"
    >
      <span class="i-lucide-languages size-4 text-n-slate-11" />
      <div class="flex flex-col">
        <span class="text-sm text-n-slate-12">
          {{ t('CLINIC_OVERVIEW.LANGUAGES.TITLE') }}
        </span>
        <span class="text-xs text-n-slate-11">{{ languageNames }}</span>
      </div>
    </div>
  </OverviewCard>
</template>
