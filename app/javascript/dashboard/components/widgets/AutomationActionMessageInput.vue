<script setup>
import { computed } from 'vue';

import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import AutomationActionTemplateFallback from './AutomationActionTemplateFallback.vue';
import AutomationActionToggle from './AutomationActionToggle.vue';

// `send_message` params: `[text]`, `[text, template_params]` or
// `[text, template_params | null, { marketing: true }]`.
const props = defineProps({
  modelValue: {
    type: [Array, String],
    default: () => [],
  },
  conditions: {
    type: Array,
    default: () => [],
  },
});

const emit = defineEmits(['update:modelValue']);

const params = computed(() => [props.modelValue].flat());

const templateParams = computed(() => params.value[1] || null);
const isMarketing = computed(() => !!params.value[2]?.marketing);

const update = (text, template, marketing = isMarketing.value) => {
  if (marketing) {
    emit('update:modelValue', [text, template || null, { marketing: true }]);
    return;
  }
  emit('update:modelValue', template ? [text, template] : [text]);
};

const content = computed({
  get: () => (typeof params.value[0] === 'string' ? params.value[0] : ''),
  set: value => update(value, templateParams.value),
});

const marketing = computed({
  get: () => isMarketing.value,
  set: value => update(content.value, templateParams.value, value),
});

const onTemplateChange = (value, message) => {
  update(content.value.trim() ? content.value : message || '', value);
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <WootMessageEditor
      v-model="content"
      rows="4"
      enable-variables
      :placeholder="$t('AUTOMATION.ACTION.TEAM_MESSAGE_INPUT_PLACEHOLDER')"
      class="[&_.ProseMirror-menubar]:hidden px-3 py-1 bg-n-alpha-1 rounded-lg outline outline-1 outline-n-weak dark:outline-n-strong"
    />
    <AutomationActionTemplateFallback
      :model-value="templateParams"
      :conditions="conditions"
      @update:model-value="onTemplateChange"
    />
    <AutomationActionToggle
      v-model="marketing"
      :label="$t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_MARKETING_LABEL')"
      :description="$t('AUTOMATION.ACTION.SEND_MESSAGE_MARKETING_HELP')"
    />
  </div>
</template>
