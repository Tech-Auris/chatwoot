<script setup>
// The package's JS does not load its own styles (control positions and cursors),
// and a NodeResizeControl used on its own only resizes with an explicit node-id.
import '@vue-flow/node-resizer/dist/style.css';

import { computed, inject, nextTick, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { NodeResizeControl } from '@vue-flow/node-resizer';
import Button from 'dashboard/components-next/button/Button.vue';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import { STICKY_COLORS } from '../blockTypes';
import { FLOW_EDITOR_CONTEXT } from '../context';

// A note on the canvas (like n8n's sticky notes): Markdown text, a color and a
// size. Double-click edits it; the sides stretch it one way, the corners keep
// its proportions. The editor provides `noteActions`, the read-only canvas of
// the Executions tab does not.
const props = defineProps({
  id: { type: String, required: true },
  data: { type: Object, default: () => ({}) },
  selected: { type: Boolean, default: false },
});

defineOptions({ inheritAttrs: false });

const { t } = useI18n();
const { formatMessage } = useMessageFormatter();
const { noteActions } = inject(FLOW_EDITOR_CONTEXT);

const MIN_SIZE = { width: 160, height: 80 };
const SIDES = [
  { position: 'left', class: '!w-3' },
  { position: 'right', class: '!w-3' },
  { position: 'top', class: '!h-3' },
  { position: 'bottom', class: '!h-3' },
];
const CORNERS = ['top-left', 'top-right', 'bottom-left', 'bottom-right'];

const editing = ref(false);
const draft = ref('');
const textareaRef = ref(null);

const colorClass = computed(
  () => STICKY_COLORS[props.data.color] || STICKY_COLORS.amber
);

const startEditing = async () => {
  if (!noteActions) return;
  draft.value = props.data.content || '';
  editing.value = true;
  await nextTick();
  textareaRef.value?.focus();
};

const stopEditing = () => {
  editing.value = false;
  if (draft.value !== (props.data.content || '')) {
    noteActions.update(props.id, { ...props.data, content: draft.value });
  }
};

const setColor = color => {
  if (color !== props.data.color) {
    noteActions.update(props.id, { ...props.data, color });
  }
};

const editable = computed(() => Boolean(noteActions) && props.selected);

const onResizeEnd = ({ params }) => {
  noteActions.resize(props.id, {
    width: Math.round(params.width),
    height: Math.round(params.height),
    position: { x: Math.round(params.x), y: Math.round(params.y) },
  });
};
</script>

<template>
  <div
    class="relative w-full h-full border rounded-lg shadow-sm"
    :class="[colorClass, selected ? 'ring-2 ring-n-brand/40' : '']"
    @dblclick.stop="startEditing"
  >
    <template v-if="editable && !editing">
      <NodeResizeControl
        v-for="side in SIDES"
        :key="side.position"
        :node-id="id"
        variant="line"
        :position="side.position"
        :min-width="MIN_SIZE.width"
        :min-height="MIN_SIZE.height"
        class="!border-transparent"
        :class="side.class"
        @resize-end="onResizeEnd"
      />
      <NodeResizeControl
        v-for="corner in CORNERS"
        :key="corner"
        :node-id="id"
        :position="corner"
        keep-aspect-ratio
        :min-width="MIN_SIZE.width"
        :min-height="MIN_SIZE.height"
        class="!size-2.5 !rounded-sm !border !border-n-brand !bg-n-solid-1"
        @resize-end="onResizeEnd"
      />
      <div
        class="absolute left-0 flex items-center gap-1 p-1 border rounded-lg shadow-sm -top-10 bg-n-solid-1 border-n-weak nodrag"
      >
        <button
          v-for="(classes, color) in STICKY_COLORS"
          :key="color"
          type="button"
          class="!p-0 !border !rounded-full size-4 shrink-0"
          :class="[classes, data.color === color ? 'ring-2 ring-n-brand' : '']"
          :title="t(`FLOW_EDITOR.STICKY.COLORS.${color.toUpperCase()}`)"
          @click.stop="setColor(color)"
        />
        <span class="w-px h-4 mx-0.5 bg-n-weak" />
        <Button
          ghost
          ruby
          xs
          icon="i-lucide-trash-2"
          :title="t('FLOW_EDITOR.STICKY.DELETE')"
          @click.stop="noteActions.remove(id)"
        />
      </div>
    </template>
    <textarea
      v-if="editing"
      ref="textareaRef"
      v-model="draft"
      class="w-full h-full p-3 text-sm bg-transparent border-0 outline-none resize-none text-n-slate-12 nodrag nowheel"
      @blur="stopEditing"
      @keydown.esc.stop="$event.target.blur()"
    />
    <div
      v-else
      v-dompurify-html="formatMessage(data.content || '', false, false)"
      class="w-full h-full p-3 overflow-hidden prose-sm prose break-words max-w-none text-n-slate-12"
    />
  </div>
</template>
