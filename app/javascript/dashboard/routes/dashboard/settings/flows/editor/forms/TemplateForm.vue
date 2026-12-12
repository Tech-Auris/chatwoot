<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Input from 'dashboard/components-next/input/Input.vue';
import FormField from './shared/FormField.vue';
import IdSelect from './shared/IdSelect.vue';
import VariableInserter from './shared/VariableInserter.vue';
import NoReplyField from './shared/NoReplyField.vue';
import MenuChannelPreview from './shared/MenuChannelPreview.vue';
import { useNodeForm } from './shared/useNodeForm';
import { templateDefaults } from './shared/defaults';
import { appendToken } from './shared/textHelpers';
import {
  COMPONENT_TYPES,
  findComponentByType,
} from 'dashboard/helper/templateHelper';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const inboxes = useMapGetter('inboxes/getInboxes');
const getTemplates = useMapGetter('inboxes/getWhatsAppTemplates');

const form = useNodeForm(() => props.modelValue, emit, templateDefaults);

const cloudInboxes = computed(() =>
  (inboxes.value || []).filter(
    inbox =>
      inbox.channel_type === 'Channel::Whatsapp' &&
      inbox.provider === 'whatsapp_cloud'
  )
);

const inboxOptions = computed(() =>
  cloudInboxes.value.map(inbox => ({ id: inbox.id, name: inbox.name }))
);

const templateKey = template => `${template.name}::${template.language}`;

const approvedTemplates = computed(() => {
  if (!form.inbox_id) return [];
  return (getTemplates.value(form.inbox_id) || []).filter(
    template => (template.status || '').toLowerCase() === 'approved'
  );
});

const templateOptions = computed(() =>
  approvedTemplates.value.map(template => ({
    id: templateKey(template),
    name: `${template.name} (${template.language})`,
  }))
);

const selectedTemplateKey = computed(() =>
  form.template_name ? `${form.template_name}::${form.language}` : null
);

const bodyParamKeys = bodyText =>
  [...(bodyText || '').matchAll(/{{\s*([^}\s]+)\s*}}/g)]
    .map(match => match[1])
    .filter((key, index, keys) => keys.indexOf(key) === index);

const quickReplyButtons = template => {
  const buttons =
    findComponentByType(template, COMPONENT_TYPES.BUTTONS)?.buttons || [];
  return buttons
    .filter(button => button.type === 'QUICK_REPLY')
    .map((button, index) => ({ id: `b${index + 1}`, title: button.text }));
};

const applyTemplate = template => {
  const bodyText =
    findComponentByType(template, COMPONENT_TYPES.BODY)?.text || '';
  const params = {};
  bodyParamKeys(bodyText).forEach(key => {
    params[key] = form.params?.[key] || '';
  });
  form.template_name = template.name;
  form.language = template.language;
  form.category = template.category || '';
  form.body_text = bodyText;
  form.params = params;
  form.buttons = quickReplyButtons(template);
};

const clearTemplate = () => {
  form.template_name = '';
  form.language = '';
  form.category = '';
  form.body_text = '';
  form.params = {};
  form.buttons = [];
};

const inboxId = computed({
  get: () => form.inbox_id,
  set: value => {
    if (value === form.inbox_id) return;
    form.inbox_id = value;
    clearTemplate();
  },
});

const templateId = computed({
  get: () => selectedTemplateKey.value,
  set: key => {
    const template = approvedTemplates.value.find(
      item => templateKey(item) === key
    );
    if (template) applyTemplate(template);
    else clearTemplate();
  },
});

const paramKeys = computed(() => Object.keys(form.params || {}));

const isMissingTemplate = computed(
  () =>
    !!form.template_name &&
    !approvedTemplates.value.some(
      template => templateKey(template) === selectedTemplateKey.value
    )
);

const paramLabel = key => `{{${key}}}`;

const insertInParam = (key, token) => {
  form.params[key] = appendToken(form.params[key], token);
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <FormField
      :label="t('FLOW_BLOCKS.TEMPLATE.INBOX')"
      :hint="t('FLOW_BLOCKS.TEMPLATE.INBOX_HINT')"
    >
      <IdSelect
        v-model="inboxId"
        :options="inboxOptions"
        :placeholder="t('FLOW_BLOCKS.TEMPLATE.INBOX_PLACEHOLDER')"
      />
      <p v-if="!inboxOptions.length" class="mb-0 text-xs text-n-amber-11">
        {{ t('FLOW_BLOCKS.TEMPLATE.NO_CLOUD_INBOX') }}
      </p>
    </FormField>

    <FormField
      v-if="form.inbox_id"
      :label="t('FLOW_BLOCKS.TEMPLATE.TEMPLATE')"
      :error="isMissingTemplate ? t('FLOW_BLOCKS.TEMPLATE.NOT_APPROVED') : ''"
    >
      <IdSelect
        v-model="templateId"
        :options="templateOptions"
        :placeholder="t('FLOW_BLOCKS.TEMPLATE.TEMPLATE_PLACEHOLDER')"
      />
      <p v-if="!templateOptions.length" class="mb-0 text-xs text-n-slate-11">
        {{ t('FLOW_BLOCKS.TEMPLATE.NO_TEMPLATES') }}
      </p>
    </FormField>

    <template v-if="form.template_name">
      <FormField :label="t('FLOW_BLOCKS.TEMPLATE.BODY')">
        <div
          class="px-3 py-2 text-sm whitespace-pre-wrap break-words rounded-lg bg-n-alpha-1 text-n-slate-12"
        >
          {{ form.body_text }}
        </div>
      </FormField>

      <FormField
        v-if="paramKeys.length"
        :label="t('FLOW_BLOCKS.TEMPLATE.PARAMS')"
        :hint="t('FLOW_BLOCKS.TEMPLATE.PARAMS_HINT')"
      >
        <div
          v-for="key in paramKeys"
          :key="key"
          class="flex items-center gap-2"
          data-test="template-param"
        >
          <span class="w-12 text-xs tabular-nums text-n-slate-11">
            {{ paramLabel(key) }}
          </span>
          <Input v-model="form.params[key]" size="sm" class="flex-1" />
          <VariableInserter
            :flow="flow"
            :node="node"
            @insert="token => insertInParam(key, token)"
          />
        </div>
      </FormField>

      <FormField
        :label="t('FLOW_BLOCKS.TEMPLATE.BUTTONS')"
        :hint="
          form.buttons.length
            ? t('FLOW_BLOCKS.TEMPLATE.BUTTONS_HINT')
            : t('FLOW_BLOCKS.TEMPLATE.NO_BUTTONS')
        "
      >
        <MenuChannelPreview
          v-if="form.buttons.length"
          :content="form.body_text"
          :options="form.buttons"
          interactive-type="button"
        />
      </FormField>
    </template>

    <NoReplyField v-if="form.buttons.length" v-model="form.no_reply_minutes" />

    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.TEMPLATE.OTHER_CHANNELS_HINT') }}
    </p>
  </div>
</template>
