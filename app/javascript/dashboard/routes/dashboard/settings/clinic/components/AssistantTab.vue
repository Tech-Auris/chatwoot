<script setup>
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import ClinicAiProfileAPI from 'dashboard/api/clinicAiProfile';

// Read-only: the Auris team edits the assistant in Super Admin.
const { t } = useI18n();
const profile = ref(null);

const TEXT_FIELDS = [
  'assistant_role',
  'objective',
  'scope',
  'writing_style',
  'human_escalation',
];

onMounted(async () => {
  const { data } = await ClinicAiProfileAPI.get();
  profile.value = data.payload;
});
</script>

<template>
  <div v-if="profile" class="flex flex-col gap-5">
    <p class="text-xs text-n-slate-11">
      {{ t('CLINIC_SETTINGS.ASSISTANT.READ_ONLY') }}
    </p>
    <p v-if="!profile.assistant_name" class="text-sm text-n-slate-11">
      {{ t('CLINIC_SETTINGS.ASSISTANT.EMPTY') }}
    </p>
    <template v-else>
      <h3 class="text-base font-semibold text-n-slate-12">
        {{ profile.assistant_name }}
      </h3>
      <div
        v-for="field in TEXT_FIELDS"
        v-show="profile[field]"
        :key="field"
        class="flex flex-col gap-1"
      >
        <span class="text-sm font-medium text-n-slate-12">
          {{ t(`CLINIC_SETTINGS.ASSISTANT.FIELDS.${field.toUpperCase()}`) }}
        </span>
        <p class="text-sm whitespace-pre-line text-n-slate-11">
          {{ profile[field] }}
        </p>
      </div>
      <div v-if="profile.restrictions.length" class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('CLINIC_SETTINGS.ASSISTANT.FIELDS.RESTRICTIONS') }}
        </span>
        <ul class="text-sm list-disc ltr:pl-5 rtl:pr-5 text-n-slate-11">
          <li v-for="rule in profile.restrictions" :key="rule">{{ rule }}</li>
        </ul>
      </div>
      <span class="text-sm text-n-slate-11">
        {{ t('CLINIC_SETTINGS.ASSISTANT.FIELDS.LANGUAGES') }}:
        {{ profile.languages.join(', ') }}
      </span>
    </template>
    <div v-if="profile.tools.length" class="flex flex-col gap-2">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('CLINIC_SETTINGS.ASSISTANT.TOOLS') }}
      </span>
      <div class="flex flex-wrap gap-2">
        <span
          v-for="tool in profile.tools"
          :key="tool.name"
          class="px-2 py-0.5 text-xs rounded-md"
          :class="
            tool.enabled
              ? 'bg-n-teal-3 text-n-teal-11'
              : 'bg-n-slate-3 text-n-slate-11 line-through'
          "
        >
          {{ tool.name }}
        </span>
      </div>
    </div>
  </div>
</template>
