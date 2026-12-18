<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ClinicAiProfileAPI from 'dashboard/api/clinicAiProfile';
import Button from 'dashboard/components-next/button/Button.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import Input from 'dashboard/components-next/input/Input.vue';

// Read-only: the Auris team edits the assistant in Super Admin. Only the name
// opens to administrators and managers, and it's also the secretary's in the
// Clínica virtual.
defineProps({ disabled: { type: Boolean, default: false } });

const { t } = useI18n();
const profile = ref(null);
const name = ref('');
const isSaving = ref(false);

const TEXT_FIELDS = [
  'assistant_role',
  'objective',
  'scope',
  'writing_style',
  'human_escalation',
];

const HELP = {
  assistant_role: 'ASSISTANT.ROLE',
  objective: 'ASSISTANT.OBJECTIVE',
  scope: 'ASSISTANT.SCOPE',
  writing_style: 'ASSISTANT.WRITING_STYLE',
  human_escalation: 'ASSISTANT.ESCALATION',
};

const show = payload => {
  profile.value = payload;
  name.value = payload.assistant_name || '';
};

// Set up in Super Admin: anything beyond the name.
const isSetUp = computed(() => TEXT_FIELDS.some(field => profile.value[field]));

const canSaveName = computed(
  () =>
    !!name.value.trim() && name.value.trim() !== profile.value.assistant_name
);

const saveName = async () => {
  isSaving.value = true;
  try {
    const { data } = await ClinicAiProfileAPI.updateName(name.value.trim());
    show(data.payload);
    useAlert(t('CLINIC_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(t('CLINIC_SETTINGS.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};

onMounted(async () => {
  const { data } = await ClinicAiProfileAPI.get();
  show(data.payload);
});
</script>

<template>
  <div v-if="profile" class="flex flex-col gap-5">
    <div class="flex flex-col gap-1">
      <div class="flex items-end gap-2">
        <div class="flex flex-col w-full max-w-xs gap-1">
          <FieldHelpLabel
            :label="t('CLINIC_SETTINGS.ASSISTANT.NAME')"
            help-key="ASSISTANT.NAME"
            for="clinic-assistant-name"
          />
          <Input
            id="clinic-assistant-name"
            v-model="name"
            maxlength="40"
            :disabled="disabled"
          />
        </div>
        <Button
          v-if="!disabled"
          :label="t('CLINIC_SETTINGS.SAVE')"
          :is-loading="isSaving"
          :disabled="!canSaveName"
          size="sm"
          @click="saveName"
        />
      </div>
      <span class="text-xs text-n-slate-11">
        {{ t('CLINIC_SETTINGS.ASSISTANT.NAME_HINT') }}
      </span>
    </div>
    <p class="text-xs text-n-slate-11">
      {{ t('CLINIC_SETTINGS.ASSISTANT.READ_ONLY') }}
    </p>
    <p v-if="!isSetUp" class="text-sm text-n-slate-11">
      {{ t('CLINIC_SETTINGS.ASSISTANT.EMPTY') }}
    </p>
    <template v-else>
      <div
        v-for="field in TEXT_FIELDS"
        v-show="profile[field]"
        :key="field"
        class="flex flex-col gap-1"
      >
        <span class="text-sm font-medium text-n-slate-12">
          {{ t(`CLINIC_SETTINGS.ASSISTANT.FIELDS.${field.toUpperCase()}`) }}
          <FieldHelp :help-key="HELP[field]" />
        </span>
        <p class="text-sm whitespace-pre-line text-n-slate-11">
          {{ profile[field] }}
        </p>
      </div>
      <div v-if="profile.restrictions.length" class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('CLINIC_SETTINGS.ASSISTANT.FIELDS.RESTRICTIONS') }}
          <FieldHelp help-key="ASSISTANT.RESTRICTIONS" />
        </span>
        <ul class="text-sm list-disc ltr:pl-5 rtl:pr-5 text-n-slate-11">
          <li v-for="rule in profile.restrictions" :key="rule">{{ rule }}</li>
        </ul>
      </div>
      <span class="text-sm text-n-slate-11">
        {{ t('CLINIC_SETTINGS.ASSISTANT.FIELDS.LANGUAGES') }}:
        {{ profile.languages.join(', ') }}
        <FieldHelp help-key="ASSISTANT.LANGUAGES" />
      </span>
    </template>
    <div v-if="profile.tools.length" class="flex flex-col gap-2">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('CLINIC_SETTINGS.ASSISTANT.TOOLS') }}
        <FieldHelp help-key="ASSISTANT.TOOLS" />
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
