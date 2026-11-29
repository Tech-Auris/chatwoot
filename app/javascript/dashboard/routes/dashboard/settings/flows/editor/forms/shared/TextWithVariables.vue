<script setup>
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import FormField from './FormField.vue';
import VariableInserter from './VariableInserter.vue';
import { appendToken } from './textHelpers';

// A textarea with "Inserir variável" next to its label. The token picked goes
// at the end of the text.
defineProps({
  label: { type: String, default: '' },
  hint: { type: String, default: '' },
  error: { type: String, default: '' },
  placeholder: { type: String, default: '' },
  flow: { type: Object, default: null },
  node: { type: Object, default: null },
  includeFlowAnswers: { type: Boolean, default: false },
  minHeight: { type: String, default: '4rem' },
});

const text = defineModel({ type: String, default: '' });

const onInsert = token => {
  text.value = appendToken(text.value, token);
};
</script>

<template>
  <FormField :label="label" :hint="hint" :error="error">
    <template #actions>
      <VariableInserter
        :flow="flow"
        :node="node"
        :include-flow-answers="includeFlowAnswers"
        @insert="onInsert"
      />
    </template>
    <TextArea
      v-model="text"
      :placeholder="placeholder"
      :min-height="minHeight"
      max-height="16rem"
      auto-height
      resize
      :message-type="error ? 'error' : 'info'"
    />
  </FormField>
</template>
