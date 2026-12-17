<script setup>
import { useI18n } from 'vue-i18n';
import { BLOCK_ICONS } from './blocks';

// The left list of the guided setup: one button per block with its state (completed → green
// check, current → brand gradient, other → accent) and summary line. Locked blocks are disabled.
defineProps({
  // [{ id, title, summary, isCompleted, isUnlocked }] (useGuidedSetup().blocks)
  blocks: { type: Array, required: true },
  currentId: { type: String, default: '' },
});

const emit = defineEmits(['select']);
const { t } = useI18n();
</script>

<template>
  <nav
    class="relative flex-1 min-h-0 overflow-y-auto"
    :aria-label="t('GUIDED_SETUP.BLOCK_LIST_LABEL')"
  >
    <ol class="m-0 p-0 list-none flex flex-col gap-1">
      <li v-for="(block, index) in blocks" :key="block.id">
        <button
          type="button"
          :disabled="!block.isUnlocked"
          :aria-current="block.id === currentId ? 'step' : undefined"
          class="flex items-center w-full gap-3 px-3 py-3 text-left transition-colors rounded-nav compacta:py-2"
          :class="[
            block.id === currentId
              ? 'bg-n-c3 shadow-sm'
              : 'hover:enabled:bg-n-c3/60',
            { 'cursor-not-allowed opacity-50': !block.isUnlocked },
          ]"
          @click="emit('select', block.id)"
        >
          <span
            class="flex items-center justify-center rounded-control size-9 shrink-0"
            :class="
              block.isCompleted
                ? 'bg-n-success/10 text-n-success'
                : block.id === currentId
                  ? 'bg-glow-brand text-glow-core'
                  : 'bg-n-blue-2 text-n-blue-11'
            "
          >
            <span
              class="size-4"
              :class="
                block.isCompleted ? 'i-lucide-check' : BLOCK_ICONS[block.id]
              "
            />
          </span>
          <span class="flex-1 min-w-0">
            <span
              class="block text-sm truncate text-n-slate-12"
              :class="block.id === currentId ? 'font-semibold' : 'font-medium'"
            >
              {{ index + 1 }}. {{ block.title }}
            </span>
            <span class="block text-xs truncate text-n-slate-11">
              {{ block.summary }}
            </span>
          </span>
        </button>
      </li>
    </ol>
  </nav>
</template>
