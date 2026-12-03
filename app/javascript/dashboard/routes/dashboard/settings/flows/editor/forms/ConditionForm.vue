<script setup>
import { computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import FormField from './shared/FormField.vue';
import IdMultiSelect from './shared/IdMultiSelect.vue';
import { useNodeForm } from './shared/useNodeForm';
import {
  MAX_BRANCHES,
  conditionDefaults,
  newBranch,
  newRule,
} from './shared/defaults';
import { answerNodes } from './shared/validators';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const store = useStore();
const attributes = useMapGetter('attributes/getAttributes');
const labels = useMapGetter('labels/getLabels');
const inboxes = useMapGetter('inboxes/getInboxes');
const funnelStages = useMapGetter('funnelStages/getFunnelStages');
const pipelines = useMapGetter('pipelines/getPipelines');

const normalize = data => ({
  ...data,
  branches: (data.branches || []).map(branch => ({
    ...branch,
    rules: branch.rules?.length ? branch.rules : [newRule()],
  })),
});

const form = useNodeForm(
  () => props.modelValue,
  emit,
  () => conditionDefaults(t),
  normalize
);

const TEXT_OPERATORS = [
  'equal_to',
  'not_equal_to',
  'contains',
  'does_not_contain',
  'is_present',
  'is_not_present',
];
const NUMBER_OPERATORS = [
  'equal_to',
  'not_equal_to',
  'is_greater_than',
  'is_less_than',
  'is_present',
  'is_not_present',
];
const LIST_OPERATORS = [
  'equal_to',
  'not_equal_to',
  'is_present',
  'is_not_present',
];
const PRESENCE_OPERATORS = ['is_present', 'is_not_present'];
const NO_VALUE_OPERATORS = PRESENCE_OPERATORS;
const SEPARATOR = '::';

const DISPLAY_TYPE_KIND = {
  number: 'number',
  currency: 'number',
  percent: 'number',
  date: 'date',
  list: 'list',
  checkbox: 'checkbox',
};

const flowAnswerNodes = computed(() => answerNodes(props.flow, props.node?.id));

const findAttribute = (model, key) =>
  (attributes.value || []).find(
    attribute =>
      attribute.attribute_model === model && attribute.attribute_key === key
  );

// What a rule tests: its operators and the kind of value it takes.
const describe = rule => {
  const { attribute_type: type, attribute_key: key } = rule;
  if (['contact_attribute', 'conversation_attribute'].includes(type)) {
    const attribute = findAttribute(type, key);
    const kind = DISPLAY_TYPE_KIND[attribute?.attribute_display_type] || 'text';
    const operators = {
      text: TEXT_OPERATORS,
      number: NUMBER_OPERATORS,
      date: NUMBER_OPERATORS,
      list: LIST_OPERATORS,
      checkbox: ['equal_to'],
    }[kind];
    return { kind, operators, attribute };
  }
  if (type === 'contact') {
    if (key === 'phone_number')
      return {
        kind: 'text',
        operators: [...PRESENCE_OPERATORS, 'starts_with'],
      };
    return {
      kind: 'text',
      operators: [...PRESENCE_OPERATORS, 'equal_to', 'contains'],
    };
  }
  if (type === 'label')
    return { kind: 'label', operators: ['equal_to', 'not_equal_to'] };
  if (type === 'inbox') return { kind: 'inbox', operators: ['equal_to'] };
  if (type === 'funnel_stage' || type === 'pipeline_stage')
    return { kind: type, operators: ['equal_to', 'not_equal_to'] };
  if (type === 'history') return { kind: 'history', operators: ['equal_to'] };
  if (type === 'answer') {
    const answerNode = flowAnswerNodes.value.find(item => item.id === key);
    if (answerNode?.type === 'menu')
      return { kind: 'menu_answer', operators: ['equal_to'], answerNode };
    return { kind: 'text', operators: ['equal_to', 'contains'] };
  }
  return { kind: 'none', operators: [] };
};

const attributeGroups = computed(() => {
  const option = (type, key, label) => ({
    value: `${type}${SEPARATOR}${key}`,
    label,
  });
  const customAttributes = model =>
    (attributes.value || [])
      .filter(attribute => attribute.attribute_model === model)
      .map(attribute =>
        option(model, attribute.attribute_key, attribute.attribute_display_name)
      );
  const groups = [
    {
      label: t('FLOW_BLOCKS.CONDITION.GROUPS.CONTACT'),
      options: [
        option('contact', 'name', t('FLOW_BLOCKS.CONDITION.FIELDS.NAME')),
        option('contact', 'email', t('FLOW_BLOCKS.CONDITION.FIELDS.EMAIL')),
        option(
          'contact',
          'phone_number',
          t('FLOW_BLOCKS.CONDITION.FIELDS.PHONE')
        ),
        option('history', '', t('FLOW_BLOCKS.CONDITION.FIELDS.HISTORY')),
        ...customAttributes('contact_attribute'),
      ],
    },
    {
      label: t('FLOW_BLOCKS.CONDITION.GROUPS.CONVERSATION'),
      options: [
        option('label', '', t('FLOW_BLOCKS.CONDITION.FIELDS.LABEL')),
        option('inbox', '', t('FLOW_BLOCKS.CONDITION.FIELDS.INBOX')),
        option(
          'funnel_stage',
          '',
          t('FLOW_BLOCKS.CONDITION.FIELDS.FUNNEL_STAGE')
        ),
        option(
          'pipeline_stage',
          '',
          t('FLOW_BLOCKS.CONDITION.FIELDS.PIPELINE_STAGE')
        ),
        ...customAttributes('conversation_attribute'),
      ],
    },
  ];
  if (flowAnswerNodes.value.length)
    groups.push({
      label: t('FLOW_BLOCKS.CONDITION.GROUPS.ANSWERS'),
      options: flowAnswerNodes.value.map(answerNode =>
        option('answer', answerNode.id, answerNode.data?.name || answerNode.id)
      ),
    });
  return groups;
});

const OPERATOR_LABELS = {
  label: { equal_to: 'HAS', not_equal_to: 'HAS_NOT' },
  inbox: { equal_to: 'IS_ONE_OF' },
  funnel_stage: { equal_to: 'IS_IN', not_equal_to: 'IS_NOT_IN' },
  pipeline_stage: { equal_to: 'IS_IN', not_equal_to: 'IS_NOT_IN' },
  history: { equal_to: 'IS' },
  menu_answer: { equal_to: 'CHOSE' },
};

const operatorOptions = rule => {
  const { kind, operators } = describe(rule);
  return operators.map(operator => ({
    value: operator,
    label: t(
      `FLOW_BLOCKS.CONDITION.OPERATORS.${
        OPERATOR_LABELS[kind]?.[operator] || operator.toUpperCase()
      }`
    ),
  }));
};

const attributeValue = rule =>
  rule.attribute_type
    ? `${rule.attribute_type}${SEPARATOR}${rule.attribute_key || ''}`
    : '';

const setAttribute = (rule, value) => {
  const [type, key] = value.split(SEPARATOR);
  rule.attribute_type = type;
  rule.attribute_key = key || '';
  rule.operator = describe(rule).operators[0] || 'equal_to';
  rule.values = [];
};

const setOperator = (rule, operator) => {
  rule.operator = operator;
  if (NO_VALUE_OPERATORS.includes(operator)) rule.values = [];
};

const needsValue = rule =>
  !!rule.attribute_type && !NO_VALUE_OPERATORS.includes(rule.operator);

const singleValue = rule => rule.values?.[0] ?? '';
const setSingleValue = (rule, value) => {
  rule.values = value === '' || value === null ? [] : [String(value)];
};

const labelOptions = computed(() =>
  (labels.value || []).map(label => ({ id: label.title, name: label.title }))
);
const inboxOptions = computed(() =>
  (inboxes.value || []).map(inbox => ({ id: inbox.id, name: inbox.name }))
);
const funnelStageOptions = computed(() =>
  (funnelStages.value || []).map(stage => ({ id: stage.id, name: stage.name }))
);
const pipelineStageOptions = computed(() =>
  (pipelines.value || []).flatMap(pipeline =>
    (pipeline.stages || []).map(stage => ({
      id: stage.id,
      name: `${pipeline.name} · ${stage.name}`,
    }))
  )
);
const multiOptions = kind =>
  ({
    label: labelOptions.value,
    inbox: inboxOptions.value,
    funnel_stage: funnelStageOptions.value,
    pipeline_stage: pipelineStageOptions.value,
  })[kind];

const historyOptions = computed(() => [
  { value: 'new', label: t('FLOW_BLOCKS.CONDITION.HISTORY.NEW') },
  { value: 'returning', label: t('FLOW_BLOCKS.CONDITION.HISTORY.RETURNING') },
]);
const checkboxOptions = computed(() => [
  { value: 'true', label: t('FLOW_BLOCKS.COMMON.YES') },
  { value: 'false', label: t('FLOW_BLOCKS.COMMON.NO') },
]);
const listOptions = attribute =>
  (attribute?.attribute_values || []).map(value => ({ value, label: value }));
const menuAnswerOptions = answerNode =>
  (answerNode?.data?.options || []).map((option, index) => ({
    value: option.id,
    label: option.title || `${index + 1}`,
  }));

const addBranch = () => {
  if (form.branches.length >= MAX_BRANCHES) return;
  form.branches.push(
    newBranch(
      t('FLOW_BLOCKS.CONDITION.BRANCH_NAME_N', {
        number: form.branches.length + 1,
      })
    )
  );
};
const removeBranch = index => form.branches.splice(index, 1);
const moveBranch = (index, offset) => {
  const target = index + offset;
  if (target < 0 || target >= form.branches.length) return;
  const [branch] = form.branches.splice(index, 1);
  form.branches.splice(target, 0, branch);
};
const addRule = branch => branch.rules.push(newRule());
const removeRule = (branch, index) => {
  if (branch.rules.length > 1) branch.rules.splice(index, 1);
};

onMounted(() => {
  store.dispatch('funnelStages/get');
  store.dispatch('pipelines/get');
});
</script>

<template>
  <div class="flex flex-col gap-5">
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.CONDITION.INTRO') }}
    </p>

    <div
      v-for="(branch, branchIndex) in form.branches"
      :key="branch.id"
      class="flex flex-col gap-3 p-3 rounded-lg outline outline-1 outline-n-weak"
      data-test="condition-branch"
    >
      <div class="flex items-center gap-2">
        <span class="text-xs tabular-nums text-n-slate-11">
          {{ branchIndex + 1 }}
        </span>
        <Input
          v-model="branch.name"
          size="sm"
          class="flex-1"
          :placeholder="t('FLOW_BLOCKS.CONDITION.BRANCH_NAME_PLACEHOLDER')"
        />
        <Button
          type="button"
          icon="i-lucide-arrow-up"
          size="xs"
          variant="ghost"
          color="slate"
          :disabled="branchIndex === 0"
          @click="moveBranch(branchIndex, -1)"
        />
        <Button
          type="button"
          icon="i-lucide-arrow-down"
          size="xs"
          variant="ghost"
          color="slate"
          :disabled="branchIndex === form.branches.length - 1"
          @click="moveBranch(branchIndex, 1)"
        />
        <Button
          type="button"
          icon="i-lucide-trash-2"
          size="xs"
          variant="ghost"
          color="slate"
          :disabled="form.branches.length <= 1"
          @click="removeBranch(branchIndex)"
        />
      </div>

      <template v-for="(rule, ruleIndex) in branch.rules" :key="ruleIndex">
        <span
          v-if="ruleIndex > 0"
          class="text-xs font-medium uppercase text-n-slate-11"
        >
          {{ t('FLOW_BLOCKS.CONDITION.AND') }}
        </span>
        <div class="flex flex-col gap-2 p-2 rounded-lg bg-n-alpha-1">
          <div class="flex items-center gap-2">
            <Select
              :model-value="attributeValue(rule)"
              :groups="attributeGroups"
              :placeholder="t('FLOW_BLOCKS.CONDITION.ATTRIBUTE_PLACEHOLDER')"
              class="flex-1 min-w-0 [&>select]:w-full"
              @update:model-value="value => setAttribute(rule, value)"
            />
            <Button
              type="button"
              icon="i-lucide-x"
              size="xs"
              variant="ghost"
              color="slate"
              :disabled="branch.rules.length <= 1"
              @click="removeRule(branch, ruleIndex)"
            />
          </div>
          <div v-if="rule.attribute_type" class="flex flex-wrap gap-2">
            <Select
              :model-value="rule.operator"
              :options="operatorOptions(rule)"
              @update:model-value="operator => setOperator(rule, operator)"
            />
            <template v-if="needsValue(rule)">
              <IdMultiSelect
                v-if="multiOptions(describe(rule).kind)"
                v-model="rule.values"
                :options="multiOptions(describe(rule).kind)"
              />
              <Select
                v-else-if="describe(rule).kind === 'history'"
                :model-value="singleValue(rule)"
                :options="historyOptions"
                :placeholder="t('FLOW_BLOCKS.CONDITION.VALUE_PLACEHOLDER')"
                @update:model-value="value => setSingleValue(rule, value)"
              />
              <Select
                v-else-if="describe(rule).kind === 'checkbox'"
                :model-value="singleValue(rule)"
                :options="checkboxOptions"
                :placeholder="t('FLOW_BLOCKS.CONDITION.VALUE_PLACEHOLDER')"
                @update:model-value="value => setSingleValue(rule, value)"
              />
              <Select
                v-else-if="describe(rule).kind === 'list'"
                :model-value="singleValue(rule)"
                :options="listOptions(describe(rule).attribute)"
                :placeholder="t('FLOW_BLOCKS.CONDITION.VALUE_PLACEHOLDER')"
                @update:model-value="value => setSingleValue(rule, value)"
              />
              <Select
                v-else-if="describe(rule).kind === 'menu_answer'"
                :model-value="singleValue(rule)"
                :options="menuAnswerOptions(describe(rule).answerNode)"
                :placeholder="t('FLOW_BLOCKS.CONDITION.VALUE_PLACEHOLDER')"
                @update:model-value="value => setSingleValue(rule, value)"
              />
              <Input
                v-else
                :model-value="singleValue(rule)"
                :type="
                  { date: 'date', number: 'number' }[describe(rule).kind] ||
                  'text'
                "
                size="sm"
                class="flex-1 min-w-32"
                :placeholder="t('FLOW_BLOCKS.CONDITION.VALUE_PLACEHOLDER')"
                @update:model-value="value => setSingleValue(rule, value)"
              />
            </template>
          </div>
        </div>
      </template>

      <Button
        type="button"
        icon="i-lucide-plus"
        size="xs"
        variant="ghost"
        color="slate"
        class="w-fit"
        :label="t('FLOW_BLOCKS.CONDITION.ADD_RULE')"
        @click="addRule(branch)"
      />
    </div>

    <div class="flex items-center gap-2">
      <Button
        type="button"
        icon="i-lucide-plus"
        size="sm"
        variant="faded"
        color="slate"
        :label="t('FLOW_BLOCKS.CONDITION.ADD_BRANCH')"
        :disabled="form.branches.length >= MAX_BRANCHES"
        @click="addBranch"
      />
      <span
        v-if="form.branches.length >= MAX_BRANCHES"
        class="text-xs text-n-slate-11"
      >
        {{ t('FLOW_BLOCKS.CONDITION.BRANCH_LIMIT', { max: MAX_BRANCHES }) }}
      </span>
    </div>

    <FormField
      :label="t('FLOW_BLOCKS.CONDITION.ELSE')"
      :hint="t('FLOW_BLOCKS.CONDITION.ELSE_HINT')"
    />
  </div>
</template>
