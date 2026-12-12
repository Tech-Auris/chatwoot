<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
import FormField from './shared/FormField.vue';
import IdSelect from './shared/IdSelect.vue';
import TextWithVariables from './shared/TextWithVariables.vue';
import { useNodeForm } from './shared/useNodeForm';
import { settingsDefaults } from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

// Edits `flow.settings` (the Configurações block).
// The panel passes node/flow to every form; this one does not need them.
defineOptions({ inheritAttrs: false });

const { t } = useI18n();
const teams = useMapGetter('teams/getTeams');
const inboxes = useMapGetter('inboxes/getInboxes');

const form = useNodeForm(
  () => props.modelValue,
  emit,
  () => settingsDefaults(t)
);

const DEFAULT_REMINDER_MINUTES = 10;

const actionOptions = computed(() =>
  ['end', 'secretary', 'transfer'].map(value => ({
    value,
    label: t(`FLOW_BLOCKS.SETTINGS.ACTIONS.${value.toUpperCase()}`),
  }))
);

const teamOptions = computed(() =>
  (teams.value || []).map(team => ({ id: team.id, name: team.name }))
);

const inboxOptions = computed(() =>
  (inboxes.value || []).map(inbox => ({ id: inbox.id, name: inbox.name }))
);

const teamError = action =>
  action.type === 'transfer' && !action.team_id
    ? t('FLOW_BLOCKS.SETTINGS.TEAM_REQUIRED')
    : '';

const setActionType = (action, type) => {
  action.type = type;
  if (type !== 'transfer') action.team_id = null;
};

const reminderEnabled = computed({
  get: () => !!form.no_reply.reminder_minutes,
  set: enabled => {
    form.no_reply.reminder_minutes = enabled ? DEFAULT_REMINDER_MINUTES : null;
  },
});

const toNumber = value => (value === '' ? null : Number(value));
</script>

<template>
  <div class="flex flex-col gap-5">
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.SETTINGS.INTRO') }}
    </p>

    <section class="flex flex-col gap-3">
      <h3 class="mb-0 text-sm font-semibold text-n-slate-12">
        {{ t('FLOW_BLOCKS.SETTINGS.INVALID_REPLY') }}
      </h3>
      <TextWithVariables
        v-model="form.invalid_reply_message"
        :label="t('FLOW_BLOCKS.SETTINGS.INVALID_REPLY_MESSAGE')"
        :flow="flow"
      />
      <FormField
        :label="t('FLOW_BLOCKS.SETTINGS.MAX_ATTEMPTS')"
        :hint="t('FLOW_BLOCKS.SETTINGS.MAX_ATTEMPTS_HINT')"
      >
        <Input
          :model-value="form.max_attempts ?? ''"
          type="number"
          size="sm"
          class="w-24"
          @update:model-value="value => (form.max_attempts = toNumber(value))"
        />
      </FormField>
    </section>

    <section class="flex flex-col gap-3">
      <h3 class="mb-0 text-sm font-semibold text-n-slate-12">
        {{ t('FLOW_BLOCKS.SETTINGS.NO_REPLY') }}
      </h3>
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="reminderEnabled" />
        {{ t('FLOW_BLOCKS.SETTINGS.REMINDER') }}
      </label>
      <template v-if="reminderEnabled">
        <FormField :label="t('FLOW_BLOCKS.SETTINGS.REMINDER_MINUTES')">
          <Input
            :model-value="form.no_reply.reminder_minutes ?? ''"
            type="number"
            size="sm"
            class="w-24"
            @update:model-value="
              value => (form.no_reply.reminder_minutes = toNumber(value))
            "
          />
        </FormField>
        <TextWithVariables
          v-model="form.no_reply.reminder_message"
          :label="t('FLOW_BLOCKS.SETTINGS.REMINDER_MESSAGE')"
          :hint="t('FLOW_BLOCKS.SETTINGS.REMINDER_HINT')"
          :flow="flow"
        />
      </template>
      <FormField
        :label="t('FLOW_BLOCKS.SETTINGS.TIMEOUT_MINUTES')"
        :hint="t('FLOW_BLOCKS.SETTINGS.TIMEOUT_HINT')"
      >
        <Input
          :model-value="form.no_reply.timeout_minutes ?? ''"
          type="number"
          size="sm"
          class="w-24"
          @update:model-value="
            value => (form.no_reply.timeout_minutes = toNumber(value))
          "
        />
      </FormField>
      <FormField
        :label="t('FLOW_BLOCKS.SETTINGS.FALLBACK')"
        :error="teamError(form.no_reply.fallback)"
      >
        <div class="flex flex-wrap items-center gap-2">
          <Select
            :model-value="form.no_reply.fallback.type"
            :options="actionOptions"
            @update:model-value="
              type => setActionType(form.no_reply.fallback, type)
            "
          />
          <IdSelect
            v-if="form.no_reply.fallback.type === 'transfer'"
            v-model="form.no_reply.fallback.team_id"
            :options="teamOptions"
            :placeholder="t('FLOW_BLOCKS.SETTINGS.TEAM_PLACEHOLDER')"
          />
        </div>
      </FormField>
    </section>

    <section class="flex flex-col gap-3">
      <h3 class="mb-0 text-sm font-semibold text-n-slate-12">
        {{ t('FLOW_BLOCKS.SETTINGS.KEYWORDS') }}
      </h3>
      <FormField
        :label="t('FLOW_BLOCKS.SETTINGS.STOP_KEYWORDS')"
        :hint="t('FLOW_BLOCKS.SETTINGS.STOP_KEYWORDS_HINT')"
      >
        <TagInput
          v-model="form.stop_keywords"
          :placeholder="t('FLOW_BLOCKS.SETTINGS.KEYWORDS_PLACEHOLDER')"
          :auto-open-dropdown="false"
        />
      </FormField>
      <FormField
        :label="t('FLOW_BLOCKS.SETTINGS.STOP_ACTION')"
        :error="teamError(form.stop_action)"
      >
        <div class="flex flex-wrap items-center gap-2">
          <Select
            :model-value="form.stop_action.type"
            :options="actionOptions"
            @update:model-value="type => setActionType(form.stop_action, type)"
          />
          <IdSelect
            v-if="form.stop_action.type === 'transfer'"
            v-model="form.stop_action.team_id"
            :options="teamOptions"
            :placeholder="t('FLOW_BLOCKS.SETTINGS.TEAM_PLACEHOLDER')"
          />
        </div>
      </FormField>
      <FormField
        :label="t('FLOW_BLOCKS.SETTINGS.RESTART_KEYWORDS')"
        :hint="t('FLOW_BLOCKS.SETTINGS.RESTART_KEYWORDS_HINT')"
      >
        <TagInput
          v-model="form.restart_keywords"
          :placeholder="t('FLOW_BLOCKS.SETTINGS.KEYWORDS_PLACEHOLDER')"
          :auto-open-dropdown="false"
        />
      </FormField>
    </section>

    <section class="flex flex-col gap-3">
      <h3 class="mb-0 text-sm font-semibold text-n-slate-12">
        {{ t('FLOW_BLOCKS.SETTINGS.CONTACTS') }}
      </h3>
      <FormField
        :label="t('FLOW_BLOCKS.SETTINGS.DEFAULT_INBOX')"
        :hint="t('FLOW_BLOCKS.SETTINGS.DEFAULT_INBOX_HINT')"
      >
        <IdSelect
          v-model="form.default_inbox_id"
          :options="inboxOptions"
          :placeholder="t('FLOW_BLOCKS.SETTINGS.DEFAULT_INBOX_PLACEHOLDER')"
        />
      </FormField>
    </section>

    <div class="p-3 text-xs rounded-lg bg-n-alpha-1 text-n-slate-11">
      {{ t('FLOW_BLOCKS.SETTINGS.SECRETARY_NOTE') }}
    </div>
  </div>
</template>
