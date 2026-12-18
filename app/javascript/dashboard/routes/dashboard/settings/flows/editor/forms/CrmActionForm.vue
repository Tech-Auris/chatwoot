<script setup>
import { computed, nextTick, onMounted, provide, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import useAutomationValues from 'dashboard/composables/useAutomationValues';
import { useEditableAutomation } from 'dashboard/composables/useEditableAutomation';
import { showActionInput } from 'dashboard/helper/automationHelper';
import actionQueryGenerator from 'dashboard/helper/actionQueryGenerator';
import { validateActions } from 'dashboard/helper/validations';
import { provideDropdownTeleport } from 'dashboard/components-next/dropdown-menu/base/provider';
import FlowsAPI from 'dashboard/api/flows';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import AutomationActionInput from 'dashboard/components/widgets/AutomationActionInput.vue';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import {
  AUTOMATIONS,
  AUTOMATION_ACTION_TYPES,
  DEFAULT_SCHEDULED_MESSAGE_DELAY_MINUTES,
} from 'dashboard/routes/dashboard/settings/automation/constants';
import VariableInserter from './shared/VariableInserter.vue';
import AttributeTargetPicker from './shared/AttributeTargetPicker.vue';
import { shortId } from './shared/useNodeForm';
import { appendToken } from './shared/textHelpers';
import {
  isFlowAttributeAction,
  isPrivateMessageBlank,
} from './shared/validators';

// The "Ações" block: every action of the Automations, with the same inputs, plus the flow's own
// "Definir atributo" (`set_custom_attribute`), and the Automations' "Adicionar uma Nota Privada"
// (`add_private_note`) shown as "Enviar mensagem privada", written here with @ mentions. The block keeps them in the Automations' saved
// format (`action_params` with ids); the inputs work on option objects, as in Automations.
const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const store = useStore();
const { isCloudFeatureEnabled } = useAccount();
const { getActionDropdownValues } = useAutomationValues();
const { formatAutomation } = useEditableAutomation();
const allCustomAttributes = useMapGetter('attributes/getAttributes');

provideDropdownTeleport();

// Attachments belong to the flow, not to an automation rule.
provide('automationUploadAttachment', async file => {
  const { data } = await FlowsAPI.uploadAttachment(props.flow.id, file);
  return data.blob_id;
});

// An input type the Automations' input doesn't draw: the block draws the mention editor itself.
const PRIVATE_MESSAGE_INPUT = 'flow_private_message';

// The whole list goes to the inputs, so a saved action still renders; the picker hides the
// ones this account does not offer.
const actionTypes = computed(() => [
  ...AUTOMATION_ACTION_TYPES.map(action => ({
    ...action,
    label: t(`AUTOMATION.ACTIONS.${action.label}`),
    hidden:
      action.hidden ||
      (action.key === 'add_sla' && !isCloudFeatureEnabled('sla')),
    ...(action.key === 'add_private_note' && {
      label: t('FLOW_BLOCKS.CRM_ACTION.ACTIONS.ADD_PRIVATE_NOTE'),
      inputType: PRIVATE_MESSAGE_INPUT,
    }),
  })),
  {
    key: 'set_custom_attribute',
    label: t('FLOW_BLOCKS.CRM_ACTION.ACTIONS.SET_CUSTOM_ATTRIBUTE'),
    inputType: null,
  },
]);

const rows = ref([]);
// Loaded: the rows show. Ready: their changes are edits to emit.
const isLoaded = ref(false);
const isReady = ref(false);

const newRow = action => ({ key: shortId(), action });

const hydrate = () => {
  const saved = JSON.parse(JSON.stringify(props.modelValue.actions || []));
  rows.value = saved.map(action => {
    if (isFlowAttributeAction(action)) return newRow(action);
    const [formatted] = formatAutomation(
      { conditions: [], actions: [action] },
      allCustomAttributes.value || [],
      AUTOMATIONS,
      actionTypes.value
    ).actions;
    return newRow(formatted);
  });
};

// The e-mail input keeps the teams it opened with as options until it is edited.
const toSavedActions = actions =>
  actionQueryGenerator(actions).map(action =>
    action.action_name === 'send_email_to_team'
      ? {
          ...action,
          action_params: action.action_params.map(param => ({
            ...param,
            team_ids: (param.team_ids || []).map(team => team?.id ?? team),
          })),
        }
      : action
  );

watch(
  rows,
  () => {
    if (!isReady.value) return;
    emit('update:modelValue', {
      ...props.modelValue,
      actions: toSavedActions(rows.value.map(row => row.action)),
    });
  },
  { deep: true }
);

const defaultParams = name => {
  if (name === 'set_custom_attribute')
    return [{ target: 'contact', key: '', value: '' }];
  if (name === 'remove_custom_attribute')
    return [{ target: 'contact', key: '' }];
  if (name === 'create_scheduled_message')
    return [{ delay_minutes: DEFAULT_SCHEDULED_MESSAGE_DELAY_MINUTES }];
  return [];
};

const addAction = () =>
  rows.value.push(newRow({ action_name: 'add_label', action_params: [] }));

const resetAction = row => {
  row.action = {
    ...row.action,
    action_params: defaultParams(row.action.action_name),
  };
};

const removeAction = index => rows.value.splice(index, 1);

const moveAction = (index, offset) => {
  const target = index + offset;
  if (target < 0 || target >= rows.value.length) return;
  const [row] = rows.value.splice(index, 1);
  rows.value.splice(target, 0, row);
};

const showsAutomationInput = action =>
  !isFlowAttributeAction(action) &&
  showActionInput(actionTypes.value, action.action_name);

// The rule's conditions tell the message inputs which inbox the templates come from.
const actionConditions = computed(() => {
  const trigger = props.flow?.trigger || {};
  const conditions =
    trigger.type === 'event' ? [...(trigger.event?.conditions || [])] : [];
  const inboxIds = [
    ...(['conversation_started', 'keyword'].includes(trigger.type)
      ? trigger.inbox_ids || []
      : []),
    props.flow?.settings?.default_inbox_id,
  ].filter(Boolean);
  if (inboxIds.length) {
    conditions.push({
      attribute_key: 'inbox_id',
      filter_operator: 'equal_to',
      values: inboxIds,
    });
  }
  return conditions;
});

const errors = computed(() =>
  validateActions(rows.value.map(row => row.action))
);

const errorMessage = (row, index) => {
  if (isFlowAttributeAction(row.action)) {
    return row.action.action_params?.[0]?.key
      ? ''
      : t('FLOW_BLOCKS.CRM_ACTION.ATTRIBUTE_REQUIRED');
  }
  if (isPrivateMessageBlank(row.action)) {
    return t('FLOW_BLOCKS.CRM_ACTION.PRIVATE_MESSAGE_REQUIRED');
  }
  const code = errors.value[`action_${index}`];
  return code ? t(`AUTOMATION.ERRORS.${code}`) : '';
};

// A saved attachment is only known by its blob id here.
const fileName = action => {
  const params = action.action_params || [];
  const blobId =
    action.action_name === 'create_scheduled_message'
      ? params[0]?.blob_id
      : action.action_name === 'send_attachment' && params[0];
  return blobId ? t('AUTOMATION.ATTACHMENT.LABEL_UPLOADED') : '';
};

const attributeParam = action => action.action_params?.[0] || {};

const attributeTarget = action => {
  const { target, key } = attributeParam(action);
  return key ? { type: `${target}_attribute`, key } : null;
};

const setAttributeTarget = (row, value) => {
  row.action = {
    ...row.action,
    action_params: [
      {
        ...attributeParam(row.action),
        target:
          value?.type === 'conversation_attribute' ? 'conversation' : 'contact',
        key: value?.key || '',
      },
    ],
  };
};

const setAttributeValue = (row, value) => {
  row.action = {
    ...row.action,
    action_params: [{ ...attributeParam(row.action), value }],
  };
};

const isPrivateMessage = action => action.action_name === 'add_private_note';

const privateMessage = action => {
  const text = action.action_params?.[0];
  return typeof text === 'string' ? text : '';
};

const setPrivateMessage = (row, text) => {
  row.action = { ...row.action, action_params: [text] };
};

const insertInAttributeValue = (row, token) =>
  setAttributeValue(row, appendToken(attributeParam(row.action).value, token));

onMounted(async () => {
  await Promise.allSettled(
    [
      'labels/get',
      'teams/get',
      'agents/get',
      'attributes/get',
      'funnelStages/get',
      'pipelines/get',
      'lossReasons/get',
      'conversionEvents/get',
      'flows/get',
    ].map(action => store.dispatch(action))
  );
  hydrate();
  isLoaded.value = true;
  // Inputs may tidy their params as they mount; opening the block is not an edit.
  await nextTick();
  isReady.value = true;
});
</script>

<template>
  <div class="flex flex-col gap-4">
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.CRM_ACTION.INTRO') }}
    </p>

    <div v-if="!isLoaded" class="flex justify-center py-4">
      <Spinner />
    </div>

    <template v-else>
      <div
        v-for="(row, index) in rows"
        :key="row.key"
        class="flex flex-col gap-2 p-3 rounded-lg outline outline-1 outline-n-weak"
        data-test="crm-action"
      >
        <div class="flex items-center gap-1">
          <span class="flex-1 text-xs tabular-nums text-n-slate-11">
            {{ index + 1 }}
          </span>
          <Button
            type="button"
            icon="i-lucide-arrow-up"
            size="xs"
            variant="ghost"
            color="slate"
            :disabled="index === 0"
            @click="moveAction(index, -1)"
          />
          <Button
            type="button"
            icon="i-lucide-arrow-down"
            size="xs"
            variant="ghost"
            color="slate"
            :disabled="index === rows.length - 1"
            @click="moveAction(index, 1)"
          />
        </div>
        <ul class="p-0 m-0 list-none">
          <AutomationActionInput
            v-model="row.action"
            :action-types="actionTypes"
            :dropdown-values="getActionDropdownValues(row.action.action_name)"
            :show-action-input="showsAutomationInput(row.action)"
            :conditions="actionConditions"
            :error-message="errorMessage(row, index)"
            :initial-file-name="fileName(row.action)"
            @reset-action="resetAction(row)"
            @remove-action="removeAction(index)"
          >
            <template v-if="isFlowAttributeAction(row.action)">
              <AttributeTargetPicker
                :model-value="attributeTarget(row.action)"
                @update:model-value="value => setAttributeTarget(row, value)"
              />
              <div
                v-if="row.action.action_name === 'set_custom_attribute'"
                class="flex items-center gap-2"
              >
                <Input
                  :model-value="attributeParam(row.action).value || ''"
                  size="sm"
                  class="flex-1"
                  :placeholder="t('FLOW_BLOCKS.CRM_ACTION.VALUE_PLACEHOLDER')"
                  @update:model-value="value => setAttributeValue(row, value)"
                />
                <VariableInserter
                  :flow="flow"
                  :node="node"
                  @insert="token => insertInAttributeValue(row, token)"
                />
              </div>
            </template>
            <template v-else-if="isPrivateMessage(row.action)">
              <div
                class="is-private px-3 py-1 rounded-lg bg-n-amber-2/50 outline outline-1 outline-n-amber-5 [&_.ProseMirror-menubar]:hidden"
                data-test="private-message"
              >
                <WootMessageEditor
                  :model-value="privateMessage(row.action)"
                  is-private
                  :focus-on-mount="false"
                  :enable-copilot="false"
                  :placeholder="
                    t('FLOW_BLOCKS.CRM_ACTION.PRIVATE_MESSAGE_PLACEHOLDER')
                  "
                  @update:model-value="value => setPrivateMessage(row, value)"
                />
              </div>
              <p class="mb-0 text-xs text-n-slate-11">
                {{ t('FLOW_BLOCKS.CRM_ACTION.PRIVATE_MESSAGE_HINT') }}
              </p>
            </template>
          </AutomationActionInput>
        </ul>
      </div>

      <p v-if="!rows.length" class="mb-0 text-sm text-n-slate-11">
        {{ t('FLOW_BLOCKS.CRM_ACTION.EMPTY') }}
      </p>

      <Button
        type="button"
        icon="i-lucide-plus"
        size="sm"
        variant="faded"
        color="slate"
        class="w-fit"
        :label="t('FLOW_BLOCKS.CRM_ACTION.ADD_ACTION')"
        @click="addAction"
      />
    </template>
  </div>
</template>
