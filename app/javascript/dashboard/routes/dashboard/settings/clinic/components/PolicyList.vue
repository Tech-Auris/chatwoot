<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Select from 'dashboard/components-next/select/Select.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import ListEditor from './ListEditor.vue';
import { POLICY_STATES, LIMITS } from '../helpers';

// A rule list with an explicit state: blank ("não preenchido") is never read as "no policy".
defineProps({
  label: { type: String, required: true },
  disabled: { type: Boolean, default: false },
  helpKey: { type: String, default: '' },
});

const state = defineModel('state', { type: String, required: true });
const rules = defineModel('rules', { type: Array, required: true });
const { t } = useI18n();

const options = computed(() =>
  POLICY_STATES.map(value => ({
    value,
    label: t(`CLINIC_SETTINGS.POLICY_STATE.${value.toUpperCase()}`),
  }))
);
</script>

<template>
  <div class="flex flex-col gap-2">
    <div class="flex items-center justify-between gap-3">
      <span
        class="text-sm font-medium"
        :class="state === 'unset' ? 'text-n-ruby-11' : 'text-n-slate-12'"
      >
        {{ label }}
        <FieldHelp v-if="helpKey" :help-key="helpKey" />
      </span>
      <Select v-model="state" :options="options" :disabled="disabled" />
    </div>
    <ListEditor
      v-if="state === 'rules'"
      v-model="rules"
      :max="LIMITS.rules"
      :disabled="disabled"
    />
  </div>
</template>
