<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import FormField from './shared/FormField.vue';
import IdSelect from './shared/IdSelect.vue';
import TextWithVariables from './shared/TextWithVariables.vue';
import { useNodeForm } from './shared/useNodeForm';
import { transferDefaults } from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const teams = useMapGetter('teams/getTeams');
const agents = useMapGetter('agents/getVerifiedNonInternalAgents');

const form = useNodeForm(() => props.modelValue, emit, transferDefaults);

const teamOptions = computed(() =>
  (teams.value || []).map(team => ({ id: team.id, name: team.name }))
);
const agentOptions = computed(() =>
  (agents.value || []).map(agent => ({ id: agent.id, name: agent.name }))
);

const destinationError = computed(() =>
  form.team_id || form.agent_id
    ? ''
    : t('FLOW_BLOCKS.TRANSFER.DESTINATION_REQUIRED')
);
</script>

<template>
  <div class="flex flex-col gap-5">
    <FormField
      :label="t('FLOW_BLOCKS.TRANSFER.DESTINATION')"
      :hint="t('FLOW_BLOCKS.TRANSFER.DESTINATION_HINT')"
      :error="destinationError"
    >
      <div class="flex flex-wrap items-center gap-2">
        <IdSelect
          v-model="form.team_id"
          :options="teamOptions"
          :placeholder="t('FLOW_BLOCKS.TRANSFER.TEAM_PLACEHOLDER')"
        />
        <IdSelect
          v-model="form.agent_id"
          :options="agentOptions"
          :placeholder="t('FLOW_BLOCKS.TRANSFER.AGENT_PLACEHOLDER')"
        />
      </div>
    </FormField>
    <TextWithVariables
      v-model="form.message"
      :label="t('FLOW_BLOCKS.TRANSFER.MESSAGE')"
      :placeholder="t('FLOW_BLOCKS.TRANSFER.MESSAGE_PLACEHOLDER')"
      :flow="flow"
      :node="node"
    />
    <TextWithVariables
      v-model="form.note"
      :label="t('FLOW_BLOCKS.TRANSFER.NOTE')"
      :hint="t('FLOW_BLOCKS.TRANSFER.NOTE_HINT')"
      :flow="flow"
      :node="node"
    />
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.TRANSFER.HINT') }}
    </p>
  </div>
</template>
