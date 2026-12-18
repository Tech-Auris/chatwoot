<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';

// "Falta pouco para a sua assistente começar": the manager's essentials still missing.
const props = defineProps({
  essentials: { type: Array, required: true },
});

const emit = defineEmits(['open']);

const { t } = useI18n();

const missing = computed(() => props.essentials.filter(item => !item.done));
const managerMissing = computed(() =>
  missing.value.filter(item => item.key !== 'identity')
);
const identityMissing = computed(() =>
  missing.value.some(item => item.key === 'identity')
);
</script>

<template>
  <section
    class="flex flex-col gap-3 p-5 rounded-xl outline outline-1 outline-n-brand/25 bg-n-brand/5"
  >
    <div class="flex items-start gap-3">
      <span class="i-lucide-rocket size-5 mt-0.5 shrink-0 text-n-brand" />
      <div class="flex flex-col gap-1">
        <h2 class="text-base font-semibold text-n-slate-12">
          {{ t('CLINIC_OVERVIEW.ESSENTIAL_CARD.TITLE') }}
        </h2>
        <p class="text-sm text-n-slate-11">
          {{ t('CLINIC_OVERVIEW.ESSENTIAL_CARD.TEXT') }}
        </p>
      </div>
    </div>
    <ul class="flex flex-col gap-1.5 pl-8 m-0 list-none">
      <li
        v-for="item in managerMissing"
        :key="item.key"
        class="flex items-center gap-2 text-sm text-n-slate-12"
      >
        <span class="i-lucide-circle-dashed size-4 shrink-0 text-n-slate-10" />
        {{ t(`CLINIC_OVERVIEW.ESSENTIALS.${item.key.toUpperCase()}`) }}
      </li>
    </ul>
    <p v-if="identityMissing" class="pl-8 text-xs text-n-slate-11">
      {{ t('CLINIC_OVERVIEW.ESSENTIAL_CARD.IDENTITY_NOTE') }}
    </p>
    <Button
      :label="t('CLINIC_OVERVIEW.ESSENTIAL_CARD.CONTINUE')"
      icon="i-lucide-rocket"
      size="sm"
      class="self-start ml-8"
      @click="emit('open', { item: managerMissing[0].item })"
    />
  </section>
</template>
