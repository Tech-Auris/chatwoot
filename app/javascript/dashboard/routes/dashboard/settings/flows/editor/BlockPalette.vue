<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import { CATEGORIES, paletteTypes } from './blockTypes';
import { BLOCK_DRAG_TYPE } from './context';
import { ONCE_TYPES } from './forms/shared/validators';
import { TRIGGER_GROUPS } from './triggerCatalog';

// The "+" of the canvas: the gatilho groups (Atendimento → Conversa criada…, opened like n8n's
// app lists) and the blocks. Picking a gatilho replaces the Início's (one per flow).
const props = defineProps({
  runsOnce: { type: Boolean, default: false },
  // A flow without gatilho starts by picking one: no blocks yet.
  triggersOnly: { type: Boolean, default: false },
});

const emit = defineEmits(['add', 'trigger', 'close']);

const { t } = useI18n();
const { isCloudFeatureEnabled } = useAccount();
const query = ref('');
const openGroup = ref(null);

const term = computed(() => query.value.trim().toLowerCase());
const groupLabel = group =>
  t(`FLOW_EDITOR.TRIGGERS.GROUPS.${group.key.toUpperCase()}`);
const itemLabel = item =>
  t(`FLOW_EDITOR.TRIGGERS.ITEMS.${item.key.toUpperCase()}`);
const matchLabel = ({ group, item }) =>
  `${groupLabel(group)} → ${itemLabel(item)}`;
const itemHint = item =>
  t(`FLOW_EDITOR.TRIGGERS.HINTS.${item.key.toUpperCase()}`);
// The waits ("Cliente não respondeu"…) need the account's delayed automations.
const available = item =>
  !item.requires || isCloudFeatureEnabled(FEATURE_FLAGS.DELAYED_AUTOMATIONS);

// While searching, the matching gatilhos show flat, each with its group.
const triggerMatches = computed(() =>
  term.value
    ? TRIGGER_GROUPS.flatMap(group =>
        group.items
          .filter(available)
          .filter(item => itemLabel(item).toLowerCase().includes(term.value))
          .map(item => ({ group, item }))
      )
    : []
);

const groupItems = computed(() =>
  (openGroup.value?.items || [])
    .filter(available)
    .filter(
      item => !term.value || itemLabel(item).toLowerCase().includes(term.value)
    )
);

const groups = computed(() => {
  if (props.triggersOnly) return [];
  // A run without contact only takes the blocks that need none; the Público only exists there.
  const blocks = paletteTypes()
    .filter(block =>
      props.runsOnce
        ? ONCE_TYPES.includes(block.type)
        : block.type !== 'audience'
    )
    .filter(
      block =>
        !term.value || t(block.labelKey).toLowerCase().includes(term.value)
    );
  return CATEGORIES.map(category => ({
    ...category,
    blocks: blocks.filter(block => block.category === category.key),
  })).filter(group => group.blocks.length);
});

const isEmpty = computed(
  () =>
    Boolean(term.value) && !groups.value.length && !triggerMatches.value.length
);

const pickTrigger = item => {
  openGroup.value = null;
  query.value = '';
  emit('trigger', item);
};

const onDragStart = (event, type) => {
  event.dataTransfer.setData(BLOCK_DRAG_TYPE, type);
  event.dataTransfer.effectAllowed = 'move';
};
</script>

<template>
  <aside
    class="flex flex-col min-h-0 border-s w-72 border-n-weak bg-n-solid-1 shrink-0"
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

    <div
      v-if="openGroup"
      class="flex flex-col flex-1 min-h-0 gap-1 p-3 overflow-y-auto"
      data-test="trigger-group"
    >
      <button
        type="button"
        class="flex items-center gap-2 !px-2 !py-1.5 mb-2 text-sm font-medium text-start !rounded-lg text-n-slate-12 hover:bg-n-alpha-2"
        @click="openGroup = null"
      >
        <span class="i-lucide-arrow-left size-4 text-n-slate-11" />
        <span class="size-4" :class="openGroup.icon" />
        {{ groupLabel(openGroup) }}
      </button>
      <button
        v-for="item in groupItems"
        :key="item.key"
        type="button"
        class="flex items-start w-full gap-2 !px-2 !py-2 text-sm !rounded-lg text-start text-n-slate-12 hover:bg-n-alpha-2"
        @click="pickTrigger(item)"
      >
        <span
          class="size-4 mt-0.5 shrink-0 text-n-teal-11"
          :class="openGroup.icon"
        />
        <span class="flex flex-col min-w-0 gap-0.5">
          {{ itemLabel(item) }}
          <span class="text-xs text-n-slate-11">{{ itemHint(item) }}</span>
        </span>
      </button>
    </div>

    <div v-else class="flex flex-col flex-1 min-h-0 gap-4 p-3 overflow-y-auto">
      <p v-if="isEmpty" class="mb-0 text-sm text-n-slate-11">
        {{ t('FLOW_EDITOR.PALETTE.EMPTY') }}
      </p>

      <section v-if="!term" class="flex flex-col" data-test="trigger-groups">
        <h4 class="mb-1 text-xs font-medium uppercase text-n-slate-10">
          {{ t('FLOW_EDITOR.TRIGGERS.TITLE') }}
        </h4>
        <p class="mb-2 text-xs text-n-slate-11">
          {{ t('FLOW_EDITOR.TRIGGERS.HINT') }}
        </p>
        <button
          v-for="group in TRIGGER_GROUPS"
          :key="group.key"
          type="button"
          class="flex items-center w-full gap-2 !px-2 !py-2 text-sm !rounded-lg text-start text-n-slate-12 hover:enabled:bg-n-alpha-2 disabled:cursor-default"
          :disabled="group.soon"
          @click="openGroup = group"
        >
          <span
            class="flex items-center justify-center rounded-md size-6 shrink-0 bg-n-teal-3"
          >
            <span class="size-3.5 text-n-teal-11" :class="group.icon" />
          </span>
          <span class="flex-1" :class="{ 'text-n-slate-10': group.soon }">
            {{ groupLabel(group) }}
          </span>
          <span v-if="group.soon" class="text-xs text-n-slate-10">
            {{ t('FLOW_EDITOR.TRIGGERS.SOON') }}
          </span>
          <span v-else class="i-lucide-chevron-right size-4 text-n-slate-10" />
        </button>
      </section>

      <section v-else-if="triggerMatches.length" class="flex flex-col">
        <h4 class="mb-2 text-xs font-medium uppercase text-n-slate-10">
          {{ t('FLOW_EDITOR.TRIGGERS.TITLE') }}
        </h4>
        <button
          v-for="match in triggerMatches"
          :key="match.item.key"
          type="button"
          class="flex items-center w-full gap-2 !px-2 !py-2 text-sm !rounded-lg text-start text-n-slate-12 hover:bg-n-alpha-2"
          @click="pickTrigger(match.item)"
        >
          <span
            class="size-4 shrink-0 text-n-teal-11"
            :class="match.group.icon"
          />
          <span class="flex-1 min-w-0 truncate">
            {{ matchLabel(match) }}
          </span>
        </button>
      </section>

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
