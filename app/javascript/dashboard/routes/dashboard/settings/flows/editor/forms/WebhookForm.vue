<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import FormField from './shared/FormField.vue';
import VariableInserter from './shared/VariableInserter.vue';
import AttributeTargetPicker from './shared/AttributeTargetPicker.vue';
import { shortId, useNodeForm } from './shared/useNodeForm';
import { SECRET_MASK, webhookDefaults } from './shared/defaults';
import { runsOnce } from './shared/validators';
import { appendToken } from './shared/textHelpers';
import {
  buildWebhookBodyTemplate,
  isHttpsUrl,
  isValidJsonBody,
} from './shared/validators';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();

const normalize = data => ({
  ...data,
  headers: (data.headers || []).map(header => ({
    id: shortId(),
    key: '',
    value: '',
    secret: false,
    ...header,
  })),
  save: (data.save || []).map(row => ({
    id: shortId(),
    path: '',
    target: 'contact',
    key: '',
    ...row,
  })),
});

const form = useNodeForm(
  () => props.modelValue,
  emit,
  webhookDefaults,
  normalize
);

const methodOptions = ['GET', 'POST', 'PUT', 'PATCH'].map(method => ({
  value: method,
  label: method,
}));

const urlError = computed(() =>
  form.url && !isHttpsUrl(form.url) ? t('FLOW_BLOCKS.WEBHOOK.URL_ERROR') : ''
);

const bodyIsValid = computed(() => isValidJsonBody(form.body));

// A secret saved before comes back as "••••" and is kept unless replaced.
const isMasked = header => header.secret && header.value === SECRET_MASK;

const addHeader = () =>
  form.headers.push({ id: shortId(), key: '', value: '', secret: false });

const removeHeader = index => form.headers.splice(index, 1);

const setSecret = (header, secret) => {
  // Unmarking a saved secret must not send the mask as the plain value.
  if (!secret && isMasked(header)) header.value = '';
  header.secret = secret;
};

const addSaveRow = () =>
  form.save.push({ id: shortId(), path: '', target: 'contact', key: '' });

const removeSaveRow = index => form.save.splice(index, 1);

const saveTarget = row =>
  row.key
    ? {
        type: `${row.target}_attribute`,
        key: row.key,
      }
    : null;

const setSaveTarget = (row, value) => {
  row.target =
    value?.type === 'conversation_attribute' ? 'conversation' : 'contact';
  row.key = value?.key || '';
};

const insertInUrl = token => {
  form.url = appendToken(form.url, token);
};

const insertInBody = token => {
  form.body = appendToken(form.body, token);
};

const fillBodyTemplate = () => {
  form.body = buildWebhookBodyTemplate(props.flow, props.node?.id);
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <FormField :label="t('FLOW_BLOCKS.WEBHOOK.REQUEST')" :error="urlError">
      <template #actions>
        <VariableInserter :flow="flow" :node="node" @insert="insertInUrl" />
      </template>
      <div class="flex items-center gap-2">
        <Select v-model="form.method" :options="methodOptions" />
        <Input
          v-model="form.url"
          size="sm"
          class="flex-1"
          placeholder="https://"
          data-test="webhook-url"
          :message-type="urlError ? 'error' : 'info'"
        />
      </div>
    </FormField>

    <FormField
      :label="t('FLOW_BLOCKS.WEBHOOK.HEADERS')"
      :hint="t('FLOW_BLOCKS.WEBHOOK.HEADERS_HINT')"
    >
      <div
        v-for="(header, index) in form.headers"
        :key="header.id"
        class="flex items-center gap-2"
        data-test="webhook-header"
      >
        <Input
          v-model="header.key"
          size="sm"
          class="w-1/3"
          :placeholder="t('FLOW_BLOCKS.WEBHOOK.HEADER_KEY')"
        />
        <Input
          :model-value="isMasked(header) ? '' : header.value"
          :type="header.secret ? 'password' : 'text'"
          size="sm"
          class="flex-1"
          :placeholder="
            isMasked(header)
              ? t('FLOW_BLOCKS.WEBHOOK.SECRET_SAVED')
              : t('FLOW_BLOCKS.WEBHOOK.HEADER_VALUE')
          "
          data-test="webhook-header-value"
          @update:model-value="value => (header.value = value)"
        />
        <label class="flex items-center gap-1.5 text-xs text-n-slate-11">
          <Switch
            :model-value="header.secret"
            data-test="webhook-header-secret"
            @update:model-value="value => setSecret(header, value)"
          />
          {{ t('FLOW_BLOCKS.WEBHOOK.SECRET') }}
        </label>
        <Button
          type="button"
          icon="i-lucide-trash-2"
          size="xs"
          variant="ghost"
          color="slate"
          @click="removeHeader(index)"
        />
      </div>
      <Button
        type="button"
        icon="i-lucide-plus"
        size="xs"
        variant="ghost"
        color="slate"
        class="w-fit"
        :label="t('FLOW_BLOCKS.WEBHOOK.ADD_HEADER')"
        @click="addHeader"
      />
    </FormField>

    <FormField
      v-if="runsOnce(flow?.trigger)"
      :label="t('FLOW_BLOCKS.WEBHOOK.BATCH')"
      :hint="t('FLOW_BLOCKS.WEBHOOK.BATCH_HINT')"
    >
      <Input
        v-model.number="form.batch_size"
        type="number"
        size="sm"
        class="w-32"
        :placeholder="t('FLOW_BLOCKS.WEBHOOK.BATCH_PLACEHOLDER')"
      />
    </FormField>

    <FormField
      v-if="form.method !== 'GET'"
      :label="t('FLOW_BLOCKS.WEBHOOK.BODY')"
    >
      <template #actions>
        <Button
          type="button"
          size="xs"
          variant="ghost"
          color="slate"
          icon="i-lucide-file-json"
          :label="t('FLOW_BLOCKS.WEBHOOK.INSERT_TEMPLATE')"
          data-test="webhook-insert-template"
          @click="fillBodyTemplate"
        />
        <VariableInserter
          :flow="flow"
          :node="node"
          include-flow-answers
          @insert="insertInBody"
        />
      </template>
      <TextArea
        v-model="form.body"
        min-height="8rem"
        max-height="20rem"
        auto-height
        resize
        custom-text-area-class="font-mono !text-xs"
        :message-type="bodyIsValid ? 'info' : 'error'"
      />
      <span
        class="text-xs"
        :class="bodyIsValid ? 'text-n-teal-11' : 'text-n-ruby-11'"
        data-test="webhook-body-status"
      >
        {{
          bodyIsValid
            ? t('FLOW_BLOCKS.WEBHOOK.BODY_VALID')
            : t('FLOW_BLOCKS.WEBHOOK.BODY_INVALID')
        }}
      </span>
    </FormField>

    <FormField
      :label="t('FLOW_BLOCKS.WEBHOOK.SAVE')"
      :hint="t('FLOW_BLOCKS.WEBHOOK.SAVE_HINT')"
    >
      <div
        v-for="(row, index) in form.save"
        :key="row.id"
        class="flex items-center gap-2"
      >
        <Input
          v-model="row.path"
          size="sm"
          class="w-2/5"
          :placeholder="t('FLOW_BLOCKS.WEBHOOK.SAVE_PATH_PLACEHOLDER')"
        />
        <span class="text-n-slate-10 i-lucide-arrow-right size-4 shrink-0" />
        <div class="flex-1 min-w-0">
          <AttributeTargetPicker
            :model-value="saveTarget(row)"
            @update:model-value="value => setSaveTarget(row, value)"
          />
        </div>
        <Button
          type="button"
          icon="i-lucide-trash-2"
          size="xs"
          variant="ghost"
          color="slate"
          @click="removeSaveRow(index)"
        />
      </div>
      <Button
        type="button"
        icon="i-lucide-plus"
        size="xs"
        variant="ghost"
        color="slate"
        class="w-fit"
        :label="t('FLOW_BLOCKS.WEBHOOK.ADD_SAVE')"
        @click="addSaveRow"
      />
    </FormField>

    <div class="flex flex-col gap-1 p-3 rounded-lg bg-n-alpha-1">
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('FLOW_BLOCKS.WEBHOOK.OUTPUTS_HINT') }}
      </p>
    </div>
  </div>
</template>
