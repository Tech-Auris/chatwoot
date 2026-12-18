<script setup>
import { computed, defineAsyncComponent, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { getBlockType, isFixedNode } from './blockTypes';
import { triggerEntry } from './triggerCatalog';

// Mount with a `key` per node: the drafts are deep copies taken when the panel opens.
// Each form gets `v-model` (a deep copy of node.data; flow.trigger for StartForm, flow.settings
// for SettingsForm) plus the `node` and `flow` props, and emits `update:modelValue`.
// The Início opens the settings of its gatilho only ("Atendimento → Conversa criada"); another
// gatilho is picked in the "+" (`changeTrigger`), or the gatilho is removed (`removeTrigger`).
const props = defineProps({
  node: { type: Object, required: true },
  flow: { type: Object, required: true },
});

const emit = defineEmits([
  'apply',
  'duplicate',
  'delete',
  'close',
  'changeTrigger',
  'removeTrigger',
]);

const { t } = useI18n();

const formLoaders = import.meta.glob('./forms/*Form.vue');
const asyncForms = {};
const formFor = name => {
  const loader = formLoaders[`./forms/${name}.vue`];
  if (!loader) return null;
  asyncForms[name] ||= defineAsyncComponent(loader);
  return asyncForms[name];
};

const clone = value => JSON.parse(JSON.stringify(value ?? {}));

const panelRef = ref(null);
const removeTriggerDialogRef = ref(null);
const block = computed(() => getBlockType(props.node.type));
const isFixed = computed(() => isFixedNode(props.node));

const draftName = ref(props.node.data?.name || '');
const draftData = ref(clone(props.node.data));
const draftTrigger = ref(clone(props.flow.trigger));
const draftSettings = ref(clone(props.flow.settings));

const isStart = computed(() => props.node.type === 'start');
const entry = computed(() => triggerEntry(props.flow.trigger));
const entryLabels = computed(() => {
  if (!entry.value) return null;
  const { group, item } = entry.value;
  const key = item.key.toUpperCase();
  return {
    group: t(`FLOW_EDITOR.TRIGGERS.GROUPS.${group.key.toUpperCase()}`),
    item: t(`FLOW_EDITOR.TRIGGERS.ITEMS.${key}`),
    hint: t(`FLOW_EDITOR.TRIGGERS.HINTS.${key}`),
  };
});

const title = computed(() => {
  if (isStart.value) {
    return entryLabels.value
      ? `${entryLabels.value.group} → ${entryLabels.value.item}`
      : t('FLOW_EDITOR.BLOCKS.START');
  }
  if (isFixed.value) return t('FLOW_EDITOR.PANEL.SETTINGS_TITLE');
  return t(block.value.labelKey);
});

const apply = () => {
  if (isStart.value) {
    emit('apply', { trigger: draftTrigger.value });
  } else if (isFixed.value) {
    emit('apply', { settings: draftSettings.value });
  } else {
    emit('apply', { data: { ...draftData.value, name: draftName.value } });
  }
  panelRef.value.close();
};

// The blocks stay; the flow can't be published or activated until it has a gatilho again.
const removeTrigger = () => {
  removeTriggerDialogRef.value.close();
  emit('removeTrigger');
  panelRef.value.close();
};

onMounted(() => panelRef.value.open());
</script>

<template>
  <SidePanel
    ref="panelRef"
    :width="isStart ? 'xl' : 'lg'"
    :title="title"
    @close="emit('close')"
  >
    <div v-if="isStart" class="flex flex-col gap-6">
      <div
        v-if="entry"
        class="flex items-start gap-3 p-3 rounded-xl bg-n-alpha-1"
        data-test="trigger-entry"
      >
        <span
          class="flex items-center justify-center rounded-lg size-8 shrink-0 bg-n-teal-3"
        >
          <span class="size-4 text-n-teal-11" :class="entry.group.icon" />
        </span>
        <div class="flex flex-col flex-1 min-w-0 gap-0.5">
          <span class="text-xs text-n-slate-11">{{ entryLabels.group }}</span>
          <span class="text-sm font-medium text-n-slate-12">
            {{ entryLabels.item }}
          </span>
          <span class="text-xs text-n-slate-11">{{ entryLabels.hint }}</span>
        </div>
        <Button
          faded
          slate
          xs
          icon="i-lucide-replace"
          :label="t('FLOW_EDITOR.TRIGGERS.CHANGE')"
          @click="emit('changeTrigger')"
        />
        <Button
          faded
          ruby
          xs
          icon="i-lucide-trash-2"
          data-test="remove-trigger"
          :label="t('FLOW_EDITOR.TRIGGERS.REMOVE')"
          @click="removeTriggerDialogRef.open()"
        />
      </div>
      <component
        :is="formFor('StartForm')"
        v-if="formFor('StartForm')"
        v-model="draftTrigger"
        :node="node"
        :flow="flow"
      />
    </div>

    <component
      :is="formFor('SettingsForm')"
      v-else-if="isFixed && formFor('SettingsForm')"
      v-model="draftSettings"
      :node="node"
      :flow="flow"
    />

    <div v-else class="flex flex-col gap-6">
      <div class="flex items-end gap-3">
        <span
          class="flex items-center justify-center mb-1 rounded-lg size-8 shrink-0"
          :class="block.color.iconBg"
        >
          <span class="size-4" :class="[block.icon, block.color.icon]" />
        </span>
        <Input
          v-model="draftName"
          class="flex-1"
          :label="t('FLOW_EDITOR.PANEL.NAME')"
          :placeholder="t(block.labelKey)"
        />
        <Button
          ghost
          slate
          sm
          icon="i-lucide-copy"
          :label="t('FLOW_EDITOR.PANEL.DUPLICATE')"
          @click="emit('duplicate', node.id)"
        />
        <Button
          ghost
          ruby
          sm
          icon="i-lucide-trash-2"
          :label="t('FLOW_EDITOR.PANEL.DELETE')"
          @click="emit('delete', node.id)"
        />
      </div>
      <component
        :is="formFor(block.form)"
        v-if="formFor(block.form)"
        v-model="draftData"
        :node="node"
        :flow="flow"
      />
      <p v-else class="mb-0 text-sm text-n-slate-11">
        {{ t('FLOW_EDITOR.PANEL.FORM_UNAVAILABLE') }}
      </p>
    </div>

    <Dialog
      ref="removeTriggerDialogRef"
      type="alert"
      :title="t('FLOW_EDITOR.TRIGGERS.REMOVE_CONFIRM.TITLE')"
      :description="t('FLOW_EDITOR.TRIGGERS.REMOVE_CONFIRM.DESCRIPTION')"
      :confirm-button-label="t('FLOW_EDITOR.TRIGGERS.REMOVE_CONFIRM.CONFIRM')"
      :cancel-button-label="t('FLOW_EDITOR.TRIGGERS.REMOVE_CONFIRM.CANCEL')"
      @confirm="removeTrigger"
    />

    <template #footer>
      <div class="flex justify-end gap-2">
        <Button
          faded
          slate
          :label="t('FLOW_EDITOR.PANEL.CANCEL')"
          @click="panelRef.close()"
        />
        <Button :label="t('FLOW_EDITOR.PANEL.APPLY')" @click="apply" />
      </div>
    </template>
  </SidePanel>
</template>
