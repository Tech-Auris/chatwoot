<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// Row of highlighted numbers. Two columns on mobile, three on tablet, `cols` on desktop.
// Tile: { id?, label, value, hint?, icon, tone?: default|success|warning|destructive,
//         clickable?, active? }. Clickable tiles emit `select` with the tile.
const props = defineProps({
  tiles: { type: Array, default: () => [] },
  cols: {
    type: Number,
    default: 4,
    validator: value => [2, 3, 4, 5, 6].includes(value),
  },
});

const emit = defineEmits(['select']);

const TONE_CLASSES = {
  default: { bg: 'bg-n-brand/10', fg: 'text-n-brand' },
  success: { bg: 'bg-n-success/10', fg: 'text-n-success' },
  warning: { bg: 'bg-n-warning/10', fg: 'text-n-warning' },
  destructive: { bg: 'bg-n-destructive/10', fg: 'text-n-destructive' },
};

const COLS_CLASSES = {
  2: 'md:grid-cols-2',
  3: 'md:grid-cols-3',
  4: 'md:grid-cols-3 xl:grid-cols-4',
  5: 'md:grid-cols-3 xl:grid-cols-5',
  6: 'md:grid-cols-3 xl:grid-cols-6',
};

const toneOf = tile => TONE_CLASSES[tile.tone] || TONE_CLASSES.default;

const gridClass = computed(() => COLS_CLASSES[props.cols]);
</script>

<template>
  <div class="grid grid-cols-2 gap-3" :class="gridClass">
    <component
      :is="tile.clickable ? 'button' : 'div'"
      v-for="tile in tiles"
      :key="tile.id ?? tile.label"
      :type="tile.clickable ? 'button' : undefined"
      :aria-pressed="tile.clickable ? !!tile.active : undefined"
      class="rounded-card border border-solid bg-n-card/40 p-4 flex items-center gap-3 text-start"
      :class="{
        'transition-colors hover:bg-n-card focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-n-ring':
          tile.clickable,
        'border-n-brand ring-1 ring-n-brand bg-n-card':
          tile.clickable && tile.active,
        'border-n-weak': !(tile.clickable && tile.active),
      }"
      @click="tile.clickable && emit('select', tile)"
    >
      <div
        class="flex size-10 items-center justify-center rounded-control shrink-0"
        :class="toneOf(tile).bg"
      >
        <Icon
          :icon="tile.icon"
          class="size-5"
          :class="toneOf(tile).fg"
          aria-hidden="true"
        />
      </div>
      <div class="min-w-0">
        <p class="mb-0 text-xl font-bold tabular-nums truncate text-n-slate-12">
          {{ tile.value }}
        </p>
        <p class="mb-0 text-xs text-n-slate-11 truncate">{{ tile.label }}</p>
        <p
          v-if="tile.hint"
          class="mb-0 text-2xs text-n-slate-11/70 line-clamp-2"
        >
          {{ tile.hint }}
        </p>
      </div>
    </component>
  </div>
</template>
