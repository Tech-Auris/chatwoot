<script setup>
import { computed, inject, ref, onBeforeMount } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import FileUpload from 'vue-upload-component';

import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import DurationInput from 'dashboard/components-next/input/DurationInput.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import AutomationActionTemplateFallback from './AutomationActionTemplateFallback.vue';
import AutomationActionToggle from './AutomationActionToggle.vue';
import { DURATION_UNITS } from 'dashboard/components-next/input/constants';
import { DEFAULT_SCHEDULED_MESSAGE_DELAY_MINUTES } from 'dashboard/routes/dashboard/settings/automation/constants.js';

const props = defineProps({
  modelValue: {
    type: [Object, Array],
    default: () => ({}),
  },
  initialFileName: {
    type: String,
    default: '',
  },
  conditions: {
    type: Array,
    default: () => [],
  },
});

const emit = defineEmits(['update:modelValue']);

const MAX_DELAY_MINUTES = 999 * 24 * 60; // 999 days

const { t } = useI18n();
const store = useStore();
// The flow builder keeps the files on the flow and provides its own upload (resolves to the blob id).
const uploadAttachment = inject('automationUploadAttachment', file =>
  store.dispatch('automations/uploadAttachment', file)
);

const normalizedParams = computed(() => {
  const value = props.modelValue;
  if (Array.isArray(value)) {
    const first = value[0];
    return typeof first === 'object' && first !== null ? first : {};
  }
  return typeof value === 'object' && value !== null ? value : {};
});

const updateParams = updates => {
  const newParams = { ...normalizedParams.value, ...updates };
  emit('update:modelValue', [newParams]);
};

const content = computed({
  get: () => {
    const value = normalizedParams.value.content;
    return typeof value === 'string' ? value : '';
  },
  set: value => updateParams({ content: value }),
});

const marketing = computed({
  get: () => !!normalizedParams.value.marketing,
  set: value => updateParams({ marketing: value }),
});

const cancelOnStageExit = computed({
  get: () => !!normalizedParams.value.cancel_on_stage_exit,
  set: value => updateParams({ cancel_on_stage_exit: value }),
});

// Moving to the next stage after sending only makes sense while the contact is
// still on the stage, so it turns on (and locks) "cancel if the contact leaves".
const advanceOnSend = computed({
  get: () => !!normalizedParams.value.advance_on_send,
  set: value =>
    updateParams(
      value
        ? { advance_on_send: true, cancel_on_stage_exit: true }
        : { advance_on_send: false }
    ),
});

const holdOnReply = computed({
  get: () => !!normalizedParams.value.hold_on_reply,
  set: value => updateParams({ hold_on_reply: value }),
});

const hasStageCondition = computed(() =>
  props.conditions.some(condition =>
    ['funnel_stage_id', 'pipeline_stage_id'].includes(condition.attribute_key)
  )
);

// Only clinic pipelines: the Agendamento (`funnel_stage_id`) is moved by Auris.
const hasPipelineStageCondition = computed(() =>
  props.conditions.some(
    condition => condition.attribute_key === 'pipeline_stage_id'
  )
);

const delayMinutes = computed({
  get: () =>
    normalizedParams.value.delay_minutes ??
    DEFAULT_SCHEDULED_MESSAGE_DELAY_MINUTES,
  set: value => {
    const numValue = Math.min(
      Math.max(1, Number(value) || 1),
      MAX_DELAY_MINUTES
    );
    updateParams({ delay_minutes: numValue });
  },
});

const delayUnit = ref(DURATION_UNITS.MINUTES);

const detectUnit = minutes => {
  const m = Number(minutes) || 0;
  if (m === 0) return DURATION_UNITS.DAYS;
  if (m % (24 * 60) === 0) return DURATION_UNITS.DAYS;
  if (m % 60 === 0) return DURATION_UNITS.HOURS;
  return DURATION_UNITS.MINUTES;
};

onBeforeMount(() => {
  // Normalize delay_minutes for existing automations with invalid/out-of-range values
  // For new actions, resetAction in useAutomation.js sets the default
  const rawDelay =
    normalizedParams.value.delay_minutes ??
    DEFAULT_SCHEDULED_MESSAGE_DELAY_MINUTES;
  const clampedDelay = Math.min(
    Math.max(1, Number(rawDelay) || 1),
    MAX_DELAY_MINUTES
  );

  // Only emit if the value needs normalization to avoid unnecessary updates
  if (clampedDelay !== normalizedParams.value.delay_minutes) {
    updateParams({ delay_minutes: clampedDelay });
  }

  delayUnit.value = detectUnit(clampedDelay);
});

// Attachment handling
const attachmentState = ref('idle'); // 'idle' | 'uploading' | 'uploaded' | 'failed'
const attachmentFileName = ref(props.initialFileName || '');

const hasAttachment = computed(() => {
  const blobId = normalizedParams.value.blob_id;
  return !!blobId;
});

const attachmentLabel = computed(() => {
  if (attachmentState.value === 'uploading') {
    return t('AUTOMATION.ATTACHMENT.LABEL_UPLOADING');
  }
  if (attachmentFileName.value) {
    return attachmentFileName.value;
  }
  return t('AUTOMATION.ATTACHMENT.LABEL_IDLE');
});

const onFileUpload = async file => {
  if (!file?.file) return;

  attachmentState.value = 'uploading';
  try {
    const id = await uploadAttachment(file.file);
    updateParams({ blob_id: id });
    attachmentState.value = 'uploaded';
    attachmentFileName.value = file.file.name;
  } catch {
    attachmentState.value = 'failed';
    useAlert(t('AUTOMATION.ATTACHMENT.UPLOAD_ERROR'));
  }
};

const clearAttachment = () => {
  updateParams({ blob_id: null });
  attachmentState.value = 'idle';
  attachmentFileName.value = '';
};

const isUploading = computed(() => attachmentState.value === 'uploading');
const showActionButtons = computed(
  () => !hasAttachment.value && !isUploading.value
);

const templateParams = computed(
  () => normalizedParams.value.template_params || null
);

const onTemplateChange = (value, message) => {
  updateParams({
    template_params: value,
    content: content.value.trim() ? content.value : message || '',
  });
};
</script>

<template>
  <div class="mt-2 flex flex-col gap-1">
    <div class="flex flex-col gap-1">
      <label class="text-xs text-n-slate-11">
        {{ $t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_DELAY_LABEL') }}
      </label>
      <div class="flex items-center gap-2">
        <!-- allow 1 min to 999 days -->
        <DurationInput
          v-model:model-value="delayMinutes"
          v-model:unit="delayUnit"
          :min="1"
          :max="MAX_DELAY_MINUTES"
        />
      </div>
    </div>

    <WootMessageEditor
      v-model="content"
      rows="4"
      enable-variables
      :placeholder="$t('AUTOMATION.ACTION.TEAM_MESSAGE_INPUT_PLACEHOLDER')"
      class="action-message"
    />

    <div
      v-if="isUploading"
      class="flex items-center gap-2 text-xs text-n-slate-11"
    >
      <NextButton
        ghost
        xs
        icon="i-lucide-paperclip"
        :label="t('AUTOMATION.ATTACHMENT.LABEL_UPLOADING')"
        is-loading
        disabled
      />
    </div>

    <div v-if="showActionButtons" class="flex items-center gap-2">
      <FileUpload
        :multiple="false"
        :maximum="1"
        class="cursor-pointer [&:hover_button]:bg-n-alpha-2 [&:hover_button]:text-n-slate-12"
        @input-file="onFileUpload"
      >
        <NextButton
          ghost
          xs
          icon="i-lucide-paperclip"
          :label="t('AUTOMATION.ACTION.ATTACHMENT_ADD')"
          class="pointer-events-none"
        />
      </FileUpload>
    </div>

    <div
      v-if="hasAttachment"
      class="flex items-center gap-2 text-xs text-n-slate-11"
    >
      <span>{{ attachmentLabel }}</span>
      <NextButton ghost xs slate icon="i-lucide-x" @click="clearAttachment" />
    </div>

    <AutomationActionTemplateFallback
      :model-value="templateParams"
      :conditions="conditions"
      @update:model-value="onTemplateChange"
    />

    <AutomationActionToggle
      v-model="marketing"
      class="mt-2"
      :label="$t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_MARKETING_LABEL')"
      :description="$t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_MARKETING_HELP')"
    />

    <AutomationActionToggle
      v-if="hasStageCondition"
      v-model="cancelOnStageExit"
      :disabled="hasPipelineStageCondition && advanceOnSend"
      :label="
        $t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_CANCEL_ON_STAGE_EXIT_LABEL')
      "
      :description="
        $t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_CANCEL_ON_STAGE_EXIT_HELP')
      "
    />

    <AutomationActionToggle
      v-if="hasPipelineStageCondition"
      v-model="advanceOnSend"
      :label="$t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_ADVANCE_ON_SEND_LABEL')"
      :description="
        $t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_ADVANCE_ON_SEND_HELP')
      "
    />

    <AutomationActionToggle
      v-model="holdOnReply"
      :label="$t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_HOLD_ON_REPLY_LABEL')"
      :description="
        $t('AUTOMATION.ACTION.SCHEDULED_MESSAGE_HOLD_ON_REPLY_HELP')
      "
    />
  </div>
</template>
