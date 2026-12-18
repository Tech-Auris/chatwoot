<script setup>
import { useI18n } from 'vue-i18n';

defineProps({
  completeness: { type: Object, required: true },
});

const { t } = useI18n();
</script>

<template>
  <div
    class="flex flex-col gap-2 p-4 rounded-xl outline outline-1 outline-n-weak"
  >
    <div class="flex items-center justify-between">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('CLINIC_SETTINGS.COMPLETENESS.TITLE') }}
      </span>
      <span class="text-sm font-semibold text-n-slate-12">
        {{ completeness.score }}%
      </span>
    </div>
    <div class="h-1.5 rounded-full bg-n-slate-4">
      <div
        class="h-1.5 rounded-full bg-n-brand"
        :class="{
          'w-0': completeness.score === 0,
          'w-1/4': completeness.score > 0 && completeness.score < 40,
          'w-1/2': completeness.score >= 40 && completeness.score < 70,
          'w-3/4': completeness.score >= 70 && completeness.score < 100,
          'w-full': completeness.score === 100,
        }"
      />
    </div>
    <ul v-if="completeness.missing.length" class="flex flex-wrap gap-2">
      <li
        v-for="item in completeness.missing"
        :key="item.field"
        class="px-2 py-0.5 text-xs rounded-md"
        :class="
          item.critical
            ? 'bg-n-ruby-3 text-n-ruby-11'
            : 'bg-n-slate-3 text-n-slate-11'
        "
      >
        {{
          t(`CLINIC_SETTINGS.COMPLETENESS.FIELDS.${item.field.toUpperCase()}`)
        }}
      </li>
    </ul>
    <p
      v-if="completeness.missing.some(item => item.critical)"
      class="text-xs text-n-slate-11"
    >
      {{ t('CLINIC_SETTINGS.COMPLETENESS.CRITICAL_HINT') }}
    </p>
  </div>
</template>
