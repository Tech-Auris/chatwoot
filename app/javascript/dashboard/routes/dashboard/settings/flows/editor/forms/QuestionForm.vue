<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import FormField from './shared/FormField.vue';
import TextWithVariables from './shared/TextWithVariables.vue';
import AttributeTargetPicker from './shared/AttributeTargetPicker.vue';
import NoReplyField from './shared/NoReplyField.vue';
import { useNodeForm } from './shared/useNodeForm';
import { questionDefaults } from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const attributes = useMapGetter('attributes/getAttributes');

const form = useNodeForm(() => props.modelValue, emit, questionDefaults);

// Validation that follows from the attribute's display type. Text targets let
// the user narrow it down to a full name, a CPF or a phone.
const VALIDATION_BY_DISPLAY_TYPE = {
  text: 'text',
  link: 'text',
  number: 'number',
  currency: 'number',
  percent: 'number',
  date: 'date',
  list: 'list',
  checkbox: 'boolean',
};
const TEXT_VALIDATIONS = ['text', 'full_name', 'cpf', 'phone'];

const targetAttribute = computed(() => {
  const { type, key } = form.target || {};
  if (!['contact_attribute', 'conversation_attribute'].includes(type))
    return null;
  return (attributes.value || []).find(
    attribute =>
      attribute.attribute_model === type && attribute.attribute_key === key
  );
});

const defaultValidation = computed(() => {
  const type = form.target?.type;
  if (type === 'contact_email') return 'email';
  if (type === 'contact_name') return 'text';
  return (
    VALIDATION_BY_DISPLAY_TYPE[targetAttribute.value?.attribute_display_type] ||
    'text'
  );
});

const validationChoices = computed(() =>
  defaultValidation.value === 'text'
    ? TEXT_VALIDATIONS
    : [defaultValidation.value]
);

const validationOptions = computed(() =>
  validationChoices.value.map(value => ({
    value,
    label: t(`FLOW_BLOCKS.QUESTION.VALIDATIONS.${value.toUpperCase()}`),
  }))
);

const target = computed({
  get: () => form.target,
  set: value => {
    form.target = value || { type: 'contact_name', key: null };
    form.validation = defaultValidation.value;
  },
});

const onMinLength = value => {
  form.min_length = value === '' ? null : Number(value);
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <TextWithVariables
      v-model="form.content"
      :label="t('FLOW_BLOCKS.QUESTION.CONTENT')"
      :placeholder="t('FLOW_BLOCKS.QUESTION.CONTENT_PLACEHOLDER')"
      :flow="flow"
      :node="node"
    />

    <FormField
      :label="t('FLOW_BLOCKS.QUESTION.TARGET')"
      :hint="t('FLOW_BLOCKS.QUESTION.TARGET_HINT')"
    >
      <AttributeTargetPicker
        v-model="target"
        :types="[
          'contact_name',
          'contact_email',
          'contact_attribute',
          'conversation_attribute',
        ]"
      />
    </FormField>

    <FormField
      :label="t('FLOW_BLOCKS.QUESTION.VALIDATION')"
      :hint="t('FLOW_BLOCKS.QUESTION.VALIDATION_HINT')"
    >
      <Select
        v-model="form.validation"
        :options="validationOptions"
        :disabled="validationOptions.length === 1"
        class="!w-full [&>select]:w-full"
      />
    </FormField>

    <FormField
      v-if="form.validation === 'text'"
      :label="t('FLOW_BLOCKS.QUESTION.MIN_LENGTH')"
    >
      <Input
        :model-value="form.min_length ?? ''"
        type="number"
        size="sm"
        class="w-32"
        @update:model-value="onMinLength"
      />
    </FormField>

    <NoReplyField v-model="form.no_reply_minutes" />

    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.QUESTION.OUTPUTS_HINT') }}
    </p>
  </div>
</template>
