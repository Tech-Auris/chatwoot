<script setup>
import { computed, defineAsyncComponent, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import { getBlockType, isFixedNode } from './blockTypes';

// Mount with a `key` per node: the drafts are deep copies taken when the panel opens.
// Each form gets `v-model` (a deep copy of node.data; flow.trigger for StartForm, flow.settings
// for SettingsForm) plus the `node` and `flow` props, and emits `update:modelValue`.
const props = defineProps({
  node: { type: Object, required: true },
  flow: { type: Object, required: true },
});

const emit = defineEmits(['apply', 'duplicate', 'delete', 'close']);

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
const block = computed(() => getBlockType(props.node.type));
const isFixed = computed(() => isFixedNode(props.node));

const draftName = ref(props.node.data?.name || '');
const draftData = ref(clone(props.node.data));
const draftTrigger = ref(clone(props.flow.trigger));
const draftSettings = ref(clone(props.flow.settings));

const startNode = { id: 'start', type: 'start', data: {} };
const settingsNode = { id: 'settings', type: 'settings', data: {} };

const title = computed(() =>
  isFixed.value ? t('FLOW_EDITOR.PANEL.FIXED_TITLE') : t(block.value.labelKey)
);

const apply = () => {
  if (isFixed.value) {
    emit('apply', {
      trigger: draftTrigger.value,
      settings: draftSettings.value,
    });
  } else {
    emit('apply', { data: { ...draftData.value, name: draftName.value } });
  }
  panelRef.value.close();
};

onMounted(() => panelRef.value.open());
</script>

<template>
  <SidePanel
    ref="panelRef"
    :width="isFixed ? 'xl' : 'lg'"
    :title="title"
    @close="emit('close')"
  >
    <div v-if="isFixed" class="flex flex-col gap-8">
      <section class="flex flex-col min-w-0 gap-4">
        <h4 class="mb-0 text-sm font-medium text-n-slate-12">
          {{ t('FLOW_EDITOR.BLOCKS.START') }}
        </h4>
        <component
          :is="formFor('StartForm')"
          v-if="formFor('StartForm')"
          v-model="draftTrigger"
          :node="startNode"
          :flow="flow"
        />
        <p v-else class="mb-0 text-sm text-n-slate-11">
          {{ t('FLOW_EDITOR.PANEL.FORM_UNAVAILABLE') }}
        </p>
      </section>
      <section class="flex flex-col min-w-0 gap-4 pt-6 border-t border-n-weak">
        <h4 class="mb-0 text-sm font-medium text-n-slate-12">
          {{ t('FLOW_EDITOR.BLOCKS.SETTINGS') }}
        </h4>
        <component
          :is="formFor('SettingsForm')"
          v-if="formFor('SettingsForm')"
          v-model="draftSettings"
          :node="settingsNode"
          :flow="flow"
        />
        <p v-else class="mb-0 text-sm text-n-slate-11">
          {{ t('FLOW_EDITOR.PANEL.FORM_UNAVAILABLE') }}
        </p>
      </section>
    </div>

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
