<script setup>
import { computed, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Draggable from 'vuedraggable';
import FlowsAPI from 'dashboard/api/flows';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import FormField from './shared/FormField.vue';
import IdSelect from './shared/IdSelect.vue';
import TextWithVariables from './shared/TextWithVariables.vue';
import SegmentedChoice from './shared/SegmentedChoice.vue';
import { useNodeForm } from './shared/useNodeForm';
import {
  MAX_ATTACHMENT_BYTES,
  MAX_BALLOONS,
  MAX_DELAY_SECONDS,
  messageDefaults,
  newBalloon,
} from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();

const ACCEPT = 'image/*,application/pdf,audio/*,video/*';
const isAllowedFile = file =>
  /^(image|audio|video)\//.test(file.type) || file.type === 'application/pdf';

const normalize = data => ({
  ...data,
  messages: (data.messages?.length ? data.messages : [newBalloon()]).map(
    balloon => ({ ...newBalloon(), ...balloon })
  ),
});

const form = useNodeForm(
  () => props.modelValue,
  emit,
  messageDefaults,
  normalize
);

const fileInput = ref(null);
const pendingBalloonId = ref(null);
const uploadingId = ref(null);
const uploadErrors = reactive({});

const inboxes = useMapGetter('inboxes/getInboxes');
const inboxOptions = computed(() =>
  (inboxes.value || []).map(inbox => ({ id: inbox.id, name: inbox.name }))
);

const canAdd = computed(() => form.messages.length < MAX_BALLOONS);

const kindOptions = computed(() => [
  { value: 'text', label: t('FLOW_BLOCKS.MESSAGE.KIND_TEXT') },
  { value: 'attachment', label: t('FLOW_BLOCKS.MESSAGE.KIND_ATTACHMENT') },
]);

const addBalloon = () => {
  if (canAdd.value) form.messages.push(newBalloon());
};

const removeBalloon = index => {
  if (form.messages.length > 1) form.messages.splice(index, 1);
};

const setKind = (balloon, kind) => {
  balloon.kind = kind;
  if (kind === 'text') {
    balloon.blob_id = null;
    balloon.filename = null;
    balloon.file_type = null;
  }
};

const setDelay = (balloon, value) => {
  const seconds = Number(value) || 0;
  balloon.delay_seconds = Math.min(Math.max(seconds, 0), MAX_DELAY_SECONDS);
};

const chooseFile = balloon => {
  pendingBalloonId.value = balloon.id;
  fileInput.value?.click();
};

const onFileChosen = async event => {
  const file = event.target.files?.[0];
  // eslint-disable-next-line no-param-reassign
  event.target.value = '';
  const balloon = form.messages.find(
    item => item.id === pendingBalloonId.value
  );
  if (!file || !balloon) return;

  delete uploadErrors[balloon.id];
  if (!isAllowedFile(file)) {
    uploadErrors[balloon.id] = t('FLOW_BLOCKS.MESSAGE.FILE_TYPE_ERROR');
    return;
  }
  if (file.size > MAX_ATTACHMENT_BYTES) {
    uploadErrors[balloon.id] = t('FLOW_BLOCKS.MESSAGE.FILE_SIZE_ERROR');
    return;
  }

  uploadingId.value = balloon.id;
  try {
    const { data } = await FlowsAPI.uploadAttachment(props.flow?.id, file);
    balloon.blob_id = data.blob_id;
    balloon.filename = data.filename;
    balloon.file_type = data.file_type;
  } catch (error) {
    uploadErrors[balloon.id] = t('FLOW_BLOCKS.MESSAGE.UPLOAD_ERROR');
  } finally {
    uploadingId.value = null;
  }
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <input
      ref="fileInput"
      type="file"
      class="hidden"
      :accept="ACCEPT"
      @change="onFileChosen"
    />
    <FormField
      :label="t('FLOW_BLOCKS.MESSAGE.INBOX')"
      :hint="t('FLOW_BLOCKS.MESSAGE.INBOX_HINT')"
    >
      <IdSelect
        v-model="form.inbox_id"
        :options="inboxOptions"
        :placeholder="t('FLOW_BLOCKS.MESSAGE.INBOX_PLACEHOLDER')"
      />
    </FormField>

    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.MESSAGE.INTRO', { max: MAX_BALLOONS }) }}
    </p>

    <Draggable
      v-model="form.messages"
      item-key="id"
      handle="[data-drag-handle]"
      class="flex flex-col gap-3"
    >
      <template #item="{ element: balloon, index }">
        <div
          class="flex flex-col gap-3 p-3 rounded-lg outline outline-1 outline-n-weak"
          data-test="message-balloon"
        >
          <div class="flex items-center gap-2">
            <Icon
              icon="i-lucide-grip-vertical"
              class="flex-shrink-0 cursor-move size-4 text-n-slate-10"
              data-drag-handle
            />
            <span class="flex-1 text-sm font-medium text-n-slate-12">
              {{ t('FLOW_BLOCKS.MESSAGE.BALLOON', { number: index + 1 }) }}
            </span>
            <SegmentedChoice
              :model-value="balloon.kind"
              :options="kindOptions"
              @update:model-value="kind => setKind(balloon, kind)"
            />
            <Button
              type="button"
              icon="i-lucide-trash-2"
              size="xs"
              variant="ghost"
              color="slate"
              :disabled="form.messages.length <= 1"
              @click="removeBalloon(index)"
            />
          </div>

          <template v-if="balloon.kind === 'attachment'">
            <FormField
              :error="uploadErrors[balloon.id] || ''"
              :hint="t('FLOW_BLOCKS.MESSAGE.FILE_HINT')"
            >
              <div class="flex items-center gap-2 min-w-0">
                <Button
                  type="button"
                  icon="i-lucide-paperclip"
                  size="sm"
                  variant="faded"
                  color="slate"
                  :is-loading="uploadingId === balloon.id"
                  :label="
                    balloon.blob_id
                      ? t('FLOW_BLOCKS.MESSAGE.REPLACE_FILE')
                      : t('FLOW_BLOCKS.MESSAGE.CHOOSE_FILE')
                  "
                  @click="chooseFile(balloon)"
                />
                <span
                  v-if="balloon.filename"
                  class="min-w-0 text-sm truncate text-n-slate-12"
                >
                  {{ balloon.filename }}
                </span>
              </div>
            </FormField>
            <TextWithVariables
              v-model="balloon.content"
              :label="t('FLOW_BLOCKS.MESSAGE.CAPTION')"
              :flow="flow"
              :node="node"
            />
          </template>
          <TextWithVariables
            v-else
            v-model="balloon.content"
            :placeholder="t('FLOW_BLOCKS.MESSAGE.TEXT_PLACEHOLDER')"
            :flow="flow"
            :node="node"
          />

          <FormField
            :label="t('FLOW_BLOCKS.MESSAGE.DELAY')"
            :hint="
              t('FLOW_BLOCKS.MESSAGE.DELAY_HINT', { max: MAX_DELAY_SECONDS })
            "
          >
            <Input
              :model-value="balloon.delay_seconds"
              type="number"
              size="sm"
              class="w-32"
              @update:model-value="value => setDelay(balloon, value)"
            />
          </FormField>
        </div>
      </template>
    </Draggable>

    <Button
      type="button"
      icon="i-lucide-plus"
      size="sm"
      variant="faded"
      color="slate"
      class="w-fit"
      :label="t('FLOW_BLOCKS.MESSAGE.ADD_BALLOON')"
      :disabled="!canAdd"
      @click="addBalloon"
    />
  </div>
</template>
