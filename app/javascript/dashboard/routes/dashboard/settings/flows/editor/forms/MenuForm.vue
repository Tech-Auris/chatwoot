<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Draggable from 'vuedraggable';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
import FormField from './shared/FormField.vue';
import TextWithVariables from './shared/TextWithVariables.vue';
import SegmentedChoice from './shared/SegmentedChoice.vue';
import AttributeTargetPicker from './shared/AttributeTargetPicker.vue';
import NoReplyField from './shared/NoReplyField.vue';
import MenuChannelPreview from './shared/MenuChannelPreview.vue';
import { useNodeForm } from './shared/useNodeForm';
import {
  BUTTON_TITLE_MAX,
  LIST_BUTTON_TEXT_MAX,
  LIST_TITLE_MAX,
  MAX_BUTTON_OPTIONS,
  MAX_MENU_OPTIONS,
  menuDefaults,
  newMenuOption,
} from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();

const normalize = data => ({
  ...data,
  options: (data.options?.length ? data.options : [newMenuOption()]).map(
    option => ({ ...newMenuOption(), ...option, aliases: option.aliases || [] })
  ),
});

const form = useNodeForm(
  () => props.modelValue,
  emit,
  () => menuDefaults(t),
  normalize
);

const isButton = computed(() => form.interactive_type === 'button');
const titleMax = computed(() =>
  isButton.value ? BUTTON_TITLE_MAX : LIST_TITLE_MAX
);
const optionsLimit = computed(() =>
  isButton.value ? MAX_BUTTON_OPTIONS : MAX_MENU_OPTIONS
);
const canAddOption = computed(() => form.options.length < optionsLimit.value);

const typeOptions = computed(() => [
  {
    value: 'button',
    label: t('FLOW_BLOCKS.MENU.TYPE_BUTTON'),
    disabled: form.options.length > MAX_BUTTON_OPTIONS,
    title: t('FLOW_BLOCKS.MENU.BUTTON_LIMIT_HINT'),
  },
  { value: 'list', label: t('FLOW_BLOCKS.MENU.TYPE_LIST') },
]);

const addOptionHint = computed(() => {
  if (canAddOption.value) return '';
  return isButton.value
    ? t('FLOW_BLOCKS.MENU.BUTTON_LIMIT_HINT')
    : t('FLOW_BLOCKS.MENU.OPTIONS_LIMIT_HINT', { max: MAX_MENU_OPTIONS });
});

const addOption = () => {
  if (!canAddOption.value) return;
  form.options.push(newMenuOption());
};

const removeOption = index => {
  if (form.options.length <= 1) return;
  form.options.splice(index, 1);
};

const titleError = option => {
  if ((option.title || '').length > titleMax.value)
    return t('FLOW_BLOCKS.MENU.TITLE_TOO_LONG', { max: titleMax.value });
  return '';
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <TextWithVariables
      v-model="form.content"
      :label="t('FLOW_BLOCKS.MENU.CONTENT')"
      :placeholder="t('FLOW_BLOCKS.MENU.CONTENT_PLACEHOLDER')"
      :flow="flow"
      :node="node"
    />

    <FormField
      :label="t('FLOW_BLOCKS.MENU.FORMAT')"
      :hint="t('FLOW_BLOCKS.MENU.FORMAT_HINT')"
    >
      <SegmentedChoice v-model="form.interactive_type" :options="typeOptions" />
    </FormField>

    <FormField
      :label="t('FLOW_BLOCKS.MENU.OPTIONS')"
      :hint="t('FLOW_BLOCKS.MENU.OPTIONS_HINT')"
    >
      <Draggable
        v-model="form.options"
        item-key="id"
        handle="[data-drag-handle]"
        class="flex flex-col gap-2"
      >
        <template #item="{ element: option, index }">
          <div
            class="flex gap-2 p-2 rounded-lg outline outline-1 outline-n-weak"
            data-test="menu-option"
          >
            <Icon
              icon="i-lucide-grip-vertical"
              class="flex-shrink-0 mt-2.5 cursor-move size-4 text-n-slate-10"
              data-drag-handle
            />
            <div class="flex flex-col flex-1 min-w-0 gap-2">
              <div class="flex items-center gap-2">
                <span class="text-xs tabular-nums text-n-slate-11">
                  {{ index + 1 }}
                </span>
                <Input
                  v-model="option.title"
                  size="sm"
                  class="flex-1"
                  :maxlength="titleMax"
                  :placeholder="t('FLOW_BLOCKS.MENU.OPTION_TITLE_PLACEHOLDER')"
                  :message="titleError(option)"
                  :message-type="titleError(option) ? 'error' : 'info'"
                />
                <span class="text-xs tabular-nums text-n-slate-10">
                  {{ (option.title || '').length }}/{{ titleMax }}
                </span>
              </div>
              <TagInput
                v-model="option.aliases"
                :placeholder="t('FLOW_BLOCKS.MENU.ALIASES_PLACEHOLDER')"
                :auto-open-dropdown="false"
              />
            </div>
            <Button
              type="button"
              icon="i-lucide-trash-2"
              size="xs"
              variant="ghost"
              color="slate"
              :disabled="form.options.length <= 1"
              data-test="menu-option-remove"
              @click="removeOption(index)"
            />
          </div>
        </template>
      </Draggable>
      <div class="flex items-center gap-2">
        <Button
          type="button"
          icon="i-lucide-plus"
          size="sm"
          variant="faded"
          color="slate"
          :label="t('FLOW_BLOCKS.MENU.ADD_OPTION')"
          :disabled="!canAddOption"
          data-test="menu-add-option"
          @click="addOption"
        />
        <span v-if="addOptionHint" class="text-xs text-n-slate-11">
          {{ addOptionHint }}
        </span>
      </div>
    </FormField>

    <FormField
      v-if="!isButton"
      :label="t('FLOW_BLOCKS.MENU.LIST_BUTTON_TEXT')"
      :hint="t('FLOW_BLOCKS.MENU.LIST_BUTTON_TEXT_HINT')"
    >
      <Input
        v-model="form.list_button_text"
        size="sm"
        :maxlength="LIST_BUTTON_TEXT_MAX"
      />
    </FormField>

    <FormField
      :label="t('FLOW_BLOCKS.MENU.FOOTER')"
      :hint="t('FLOW_BLOCKS.MENU.FOOTER_HINT')"
    >
      <Input v-model="form.footer" size="sm" />
    </FormField>

    <FormField
      :label="t('FLOW_BLOCKS.MENU.SAVE_TO')"
      :hint="t('FLOW_BLOCKS.MENU.SAVE_TO_HINT')"
    >
      <AttributeTargetPicker v-model="form.save_to" allow-none />
    </FormField>

    <NoReplyField v-model="form.no_reply_minutes" />

    <FormField :label="t('FLOW_BLOCKS.PREVIEW.TITLE')">
      <MenuChannelPreview
        :content="form.content"
        :options="form.options"
        :interactive-type="form.interactive_type"
        :list-button-text="form.list_button_text"
        :footer="form.footer"
      />
    </FormField>
  </div>
</template>
