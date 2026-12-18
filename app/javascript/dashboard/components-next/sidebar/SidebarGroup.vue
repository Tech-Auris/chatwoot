<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store.js';
import {
  useSidebarContext,
  usePopoverState,
  useSidebarGroupChildren,
} from './provider';
import Policy from 'dashboard/components/policy.vue';
import Icon from 'next/icon/Icon.vue';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';
import SidebarCollapsedPopover from './SidebarCollapsedPopover.vue';

// One theme of the icon rail. A group with children opens its items in the
// panel next to the rail; a plain item is a direct link.
const props = defineProps({
  name: { type: String, required: true },
  label: { type: String, required: true },
  icon: { type: [String, Object, Function], default: null },
  to: { type: Object, default: null },
  activeOn: { type: Array, default: () => [] },
  children: { type: Array, default: undefined },
  getterKeys: { type: Object, default: () => ({}) },
  badgeVariant: { type: String, default: 'default' },
  inFooter: { type: Boolean, default: false },
});

const {
  activeGroupName,
  isPanelVisible,
  isRailExpanded,
  togglePanel,
  setPanelOpen,
  resolvePermissions,
  resolveFeatureFlag,
  resolveFeatureAccess,
} = useSidebarContext();

const {
  activePopover,
  setActivePopover,
  closeActivePopover,
  scheduleClose,
  cancelClose,
} = usePopoverState();

const router = useRouter();
const { visibleChildren, accessibleItems, activeChild } =
  useSidebarGroupChildren(() => props.children);

const showBadge = useMapGetter(props.getterKeys.badge);
const dynamicCount = useMapGetter(props.getterKeys.count);

const hasChildren = computed(
  () => Array.isArray(props.children) && props.children.length > 0
);
const hasAccessibleChildren = computed(() => visibleChildren.value.length > 0);
const isActive = computed(() => activeGroupName.value === props.name);
// The active theme merges into the panel ("connected tab") while it shows.
const isConnected = computed(() => isActive.value && isPanelVisible.value);

// With the panel closed, hovering a group still lists its items.
const isPopoverOpen = computed(() => activePopover.value === props.name);
const triggerRef = ref(null);
const triggerRect = ref({ top: 0, left: 0, bottom: 0, right: 0 });
// The sort dropdown teleports outside the popover; keep the popover open while
// it is showing so moving the cursor onto it does not close everything.
const isSortMenuOpen = ref(false);
const canHoverPopover = computed(
  () => hasChildren.value && !isPanelVisible.value
);

const openPopover = () => {
  const el = triggerRef.value?.$el ?? triggerRef.value;
  if (el) {
    const { top, left, bottom, right } = el.getBoundingClientRect();
    triggerRect.value = { top, left, bottom, right };
  }
  setActivePopover(props.name);
};

const closePopover = () => {
  if (activePopover.value === props.name) closeActivePopover();
};

const handleMouseEnter = () => {
  if (!canHoverPopover.value) return;
  cancelClose();
  openPopover();
};

const handleMouseLeave = () => {
  if (!canHoverPopover.value || isSortMenuOpen.value) return;
  scheduleClose(200);
};

const handlePopoverMouseLeave = () => {
  if (isSortMenuOpen.value) return;
  scheduleClose(100);
};

const handleSortToggle = isOpen => {
  isSortMenuOpen.value = isOpen;
  cancelClose();
};

// Same theme again toggles the panel; another theme lands on its first item.
const onGroupClick = () => {
  if (!hasChildren.value) return;
  closePopover();
  if (isActive.value) {
    togglePanel();
    return;
  }
  setPanelOpen(true);
  const firstItem = accessibleItems.value[0];
  if (firstItem) router.push(firstItem.to);
};

onMounted(() => {
  window.addEventListener('blur', closeActivePopover);
  document.addEventListener('mouseleave', closeActivePopover);
});

onUnmounted(() => {
  window.removeEventListener('blur', closeActivePopover);
  document.removeEventListener('mouseleave', closeActivePopover);
});
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <Policy
    v-if="!hasChildren || hasAccessibleChildren"
    :permissions="resolvePermissions(to)"
    :feature-flag="resolveFeatureFlag(to)"
    :feature-access="resolveFeatureAccess(to)"
    as="li"
    class="relative min-w-0 list-none select-none"
  >
    <div @mouseenter="handleMouseEnter" @mouseleave="handleMouseLeave">
      <component
        :is="to && !hasChildren ? 'router-link' : 'button'"
        ref="triggerRef"
        :to="to && !hasChildren ? to : undefined"
        :type="hasChildren ? 'button' : undefined"
        :title="label"
        :aria-label="label"
        :aria-current="isActive ? 'page' : undefined"
        draggable="false"
        class="flex items-center gap-3 rounded-[14px] text-n-c1-icon transition-colors duration-150 focus-visible:outline focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-n-ring"
        :class="[
          inFooter ? 'py-[9px] text-[13.5px]' : 'py-2.5 text-[14.5px]',
          isRailExpanded ? 'px-3' : 'justify-center px-0',
          isConnected
            ? 'w-full ltr:rounded-r-none rtl:rounded-l-none'
            : 'w-[calc(100%-10px)]',
          isActive
            ? 'bg-n-c2 font-bold text-n-slate-12'
            : 'font-medium hover:bg-n-c1-hover',
        ]"
        @click="onGroupClick"
      >
        <span class="relative flex flex-shrink-0">
          <Icon
            v-if="icon"
            :icon="icon"
            class="size-[19px]"
            :class="
              isActive
                ? 'text-n-brand drop-shadow-[0_0_5px_rgb(var(--ring)/0.55)]'
                : 'opacity-85'
            "
          />
          <span
            v-if="showBadge"
            class="absolute -top-px ltr:-right-px rtl:-left-px size-2 rounded-full border border-n-c1 bg-n-brand"
          />
          <SidebarUnreadBadge
            v-if="!isRailExpanded"
            :count="dynamicCount"
            :variant="badgeVariant"
            class="absolute -top-2.5 ltr:-right-3 rtl:-left-3 scale-90"
          />
        </span>
        <template v-if="isRailExpanded">
          <span class="flex-1 min-w-0 truncate text-start">{{ label }}</span>
          <SidebarUnreadBadge :count="dynamicCount" :variant="badgeVariant" />
        </template>
      </component>
      <SidebarCollapsedPopover
        v-if="canHoverPopover && isPopoverOpen"
        :label="label"
        :children="children"
        :active-child="activeChild"
        :trigger-rect="triggerRect"
        @close="closePopover"
        @mouseenter="cancelClose"
        @mouseleave="handlePopoverMouseLeave"
        @sort-toggle="handleSortToggle"
      />
    </div>
  </Policy>
</template>
