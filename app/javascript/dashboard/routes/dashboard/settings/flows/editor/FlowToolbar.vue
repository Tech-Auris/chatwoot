<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import WarningsPopover from './WarningsPopover.vue';

defineProps({
  paletteOpen: { type: Boolean, default: false },
  canUndo: { type: Boolean, default: false },
  canRedo: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  issues: { type: Array, required: true },
  nodes: { type: Array, required: true },
});

const emit = defineEmits([
  'togglePalette',
  'layout',
  'undo',
  'redo',
  'export',
  'import',
  'selectNode',
]);

const { t } = useI18n();
const fileInputRef = ref(null);
const warningsRef = ref(null);

const onFileChange = event => {
  const [file] = event.target.files;
  if (file) emit('import', file);
  event.target.value = '';
};

defineExpose({ openWarnings: () => warningsRef.value?.show() });
</script>

<template>
  <div
    class="flex items-center gap-1 px-4 py-2 border-b border-n-weak bg-n-solid-1"
  >
    <Button
      size="sm"
      :variant="paletteOpen ? 'faded' : 'ghost'"
      :color="paletteOpen ? 'blue' : 'slate'"
      icon="i-lucide-blocks"
      :label="t('FLOW_EDITOR.TOOLBAR.BLOCKS')"
      :disabled="disabled"
      @click="emit('togglePalette')"
    />
    <Button
      size="sm"
      ghost
      slate
      icon="i-lucide-workflow"
      :label="t('FLOW_EDITOR.TOOLBAR.LAYOUT')"
      :disabled="disabled"
      @click="emit('layout')"
    />
    <span class="w-px h-5 mx-1 bg-n-weak" />
    <Button
      size="sm"
      ghost
      slate
      icon="i-lucide-undo-2"
      :title="t('FLOW_EDITOR.TOOLBAR.UNDO_SHORTCUT')"
      :label="t('FLOW_EDITOR.TOOLBAR.UNDO')"
      :disabled="disabled || !canUndo"
      @click="emit('undo')"
    />
    <Button
      size="sm"
      ghost
      slate
      icon="i-lucide-redo-2"
      :title="t('FLOW_EDITOR.TOOLBAR.REDO_SHORTCUT')"
      :label="t('FLOW_EDITOR.TOOLBAR.REDO')"
      :disabled="disabled || !canRedo"
      @click="emit('redo')"
    />
    <span class="w-px h-5 mx-1 bg-n-weak" />
    <Button
      size="sm"
      ghost
      slate
      icon="i-lucide-download"
      :label="t('FLOW_EDITOR.TOOLBAR.EXPORT')"
      @click="emit('export')"
    />
    <Button
      size="sm"
      ghost
      slate
      icon="i-lucide-upload"
      :label="t('FLOW_EDITOR.TOOLBAR.IMPORT')"
      :disabled="disabled"
      @click="fileInputRef.click()"
    />
    <input
      ref="fileInputRef"
      type="file"
      accept="application/json,.json"
      class="hidden"
      @change="onFileChange"
    />
    <div class="flex-1" />
    <WarningsPopover
      ref="warningsRef"
      :issues="issues"
      :nodes="nodes"
      @select="emit('selectNode', $event)"
    />
  </div>
</template>
