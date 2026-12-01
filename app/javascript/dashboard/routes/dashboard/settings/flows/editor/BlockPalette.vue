<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import { CATEGORIES, paletteTypes } from './blockTypes';
import { BLOCK_DRAG_TYPE } from './context';
import { ONCE_TYPES } from './forms/shared/validators';

const props = defineProps({
  runsOnce: { type: Boolean, default: false },
});

const emit = defineEmits(['add', 'close']);

const { t } = useI18n();
const query = ref('');

const groups = computed(() => {
  const term = query.value.trim().toLowerCase();
  // A run without contact only takes the blocks that need none; the Público only exists there.
  const blocks = paletteTypes()
    .filter(block =>
      props.runsOnce ? ONCE_TYPES.includes(block.type) : block.type !== 'audience'
    )
    .filter(block => !term || t(block.labelKey).toLowerCase().includes(term));
  return CATEGORIES.map(category => ({
    ...category,
    blocks: blocks.filter(block => block.category === category.key),
  })).filter(group => group.blocks.length);
});

const onDragStart = (event, type) => {
  event.dataTransfer.setData(BLOCK_DRAG_TYPE, type);
  event.dataTransfer.effectAllowed = 'move';
};
</script>

<template>
  <aside
    class="flex flex-col w-72 min-h-0 border-s border-n-weak bg-n-solid-1 shrink-0"
    @keydown.esc="emit('close')"
  >
    <div class="flex items-center gap-2 p-3 border-b border-n-weak">
      <Input
        v-model="query"
        size="sm"
        autofocus
        class="flex-1"
        :placeholder="t('FLOW_EDITOR.PALETTE.SEARCH')"
      />
      <Button
        ghost
        slate
        xs
        icon="i-lucide-x"
        :title="t('FLOW_EDITOR.PALETTE.CLOSE')"
        @click="emit('close')"
      />
    </div>
    <div class="flex flex-col flex-1 min-h-0 gap-4 p-3 overflow-y-auto">
      <p v-if="!groups.length" class="mb-0 text-sm text-n-slate-11">
        {{ t('FLOW_EDITOR.PALETTE.EMPTY') }}
      </p>
      <section v-for="group in groups" :key="group.key" class="flex flex-col">
        <h4 class="mb-2 text-xs font-medium uppercase text-n-slate-10">
          {{ t(group.labelKey) }}
        </h4>
        <button
          v-for="block in group.blocks"
          :key="block.type"
          type="button"
          draggable="true"
          class="flex items-center w-full gap-2 px-2 py-2 text-sm rounded-lg text-start text-n-slate-12 hover:bg-n-alpha-2 cursor-grab"
          :title="t('FLOW_EDITOR.PALETTE.HINT')"
          @dragstart="onDragStart($event, block.type)"
          @click="emit('add', block.type)"
        >
          <span
            class="flex items-center justify-center rounded-md size-6 shrink-0"
            :class="block.color.iconBg"
          >
            <span class="size-3.5" :class="[block.icon, block.color.icon]" />
          </span>
          {{ t(block.labelKey) }}
        </button>
      </section>
    </div>
  </aside>
</template>
