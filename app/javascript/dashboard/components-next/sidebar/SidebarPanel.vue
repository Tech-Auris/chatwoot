<script setup>
import { useI18n } from 'vue-i18n';
import { useSidebarContext, useSidebarGroupChildren } from './provider';
import SidebarGroupLeaf from './SidebarGroupLeaf.vue';
import SidebarSubGroup from './SidebarSubGroup.vue';

// Second fold of the dual menu: the items of the theme picked on the rail.
// The active item merges into the content area ("connected tab").
const props = defineProps({
  name: { type: String, required: true },
  label: { type: String, required: true },
  children: { type: Array, required: true },
});

const { t } = useI18n();
const { togglePanel } = useSidebarContext();
const { visibleChildren, activeChild } = useSidebarGroupChildren(
  () => props.children
);
</script>

<template>
  <section
    class="group/panel flex flex-col flex-shrink-0 w-[248px] h-full min-h-0 bg-n-c2 ltr:pl-3 rtl:pr-3 py-3.5"
    :aria-label="label"
  >
    <div
      class="flex items-center gap-2 w-full px-3.5 py-1 mt-6 mb-2 font-display font-extrabold text-[17px] tracking-[-0.01em] text-n-slate-12"
    >
      <span class="flex-1 min-w-0 truncate">{{ label }}</span>
      <button
        type="button"
        class="flex flex-shrink-0 p-0.5 text-n-slate-11 opacity-0 transition-opacity group-hover/panel:opacity-50 focus-visible:opacity-100 hover:!opacity-100"
        :title="t('SIDEBAR.COLLAPSE_PANEL')"
        :aria-label="t('SIDEBAR.COLLAPSE_PANEL')"
        @click="togglePanel"
      >
        <span class="i-lucide-chevron-left rtl:rotate-180 size-4" />
      </button>
    </div>
    <nav class="flex-1 min-h-0 overflow-y-auto no-scrollbar pb-4">
      <ul class="flex flex-col gap-0.5 m-0 list-none min-w-0">
        <template v-for="child in visibleChildren" :key="child.name">
          <SidebarSubGroup
            v-if="child.children"
            :name="`${name}:${child.name}`"
            :label="child.label"
            :icon="child.icon"
            :children="child.children"
            :collapsible="child.collapsible"
            is-expanded
            :active-child="activeChild"
            :sort-options="child.sortOptions"
            :active-sort="child.activeSort"
            @update-sort="child.onSortChange"
          />
          <SidebarGroupLeaf
            v-else
            v-bind="child"
            hide-tree-line
            :active="activeChild?.name === child.name"
          />
        </template>
      </ul>
    </nav>
    <slot />
  </section>
</template>
