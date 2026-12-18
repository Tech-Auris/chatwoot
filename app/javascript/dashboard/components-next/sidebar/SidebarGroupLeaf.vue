<script setup>
import { isVNode, computed } from 'vue';
import Icon from 'next/icon/Icon.vue';
import Policy from 'dashboard/components/policy.vue';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';
import { useSidebarContext } from './provider';

const props = defineProps({
  label: { type: String, required: true },
  to: { type: [String, Object], required: true },
  icon: { type: [String, Object], default: null },
  active: { type: Boolean, default: false },
  component: { type: Function, default: null },
  badgeCount: { type: [Number, String], default: 0 },
  badgeVariant: { type: String, default: 'default' },
  // Short static pill rendered after the label — used today for "BETA" on
  // menu items still shipping under a soft launch. Prefer the numeric
  // badgeCount for anything that changes at runtime.
  tag: { type: String, default: null },
  // A padlock after the label: a screen of a plan the account doesn't have.
  locked: { type: Boolean, default: false },
  hideTreeLine: { type: Boolean, default: false },
  thinTreeLine: { type: Boolean, default: false },
});

const { resolvePermissions, resolveFeatureFlag } = useSidebarContext();

const shouldRenderComponent = computed(() => {
  return typeof props.component === 'function' || isVNode(props.component);
});

// Tree-line connector per leaf: vertical line (::before) + rounded elbow on the
// last child (::after). Logical props (start / border-s / rounded-es)
const TREE_CONNECTOR =
  "child-item before:content-[''] before:absolute before:start-0 before:w-0.5 before:h-full before:bg-n-slate-4 first:before:rounded-t last:before:h-1/5 last:after:content-[''] last:after:absolute last:after:start-0 last:after:bottom-[calc(50%_-_2px)] last:after:h-3 last:after:w-2.5 last:after:border-b-2 last:after:border-s-2 last:after:rounded-es last:after:border-n-slate-4";
</script>

<template>
  <Policy
    :permissions="resolvePermissions(to)"
    :feature-flag="resolveFeatureFlag(to)"
    as="li"
    class="relative min-w-0 text-n-slate-12"
    :class="{
      [`py-0.5 ps-2 ms-3 ${TREE_CONNECTOR}`]: !hideTreeLine,
      'before:!w-px last:after:!border-b last:after:!border-s':
        !hideTreeLine && thinTreeLine,
    }"
  >
    <component
      :is="to ? 'router-link' : 'div'"
      :to="to"
      :title="label"
      class="group flex min-w-0 items-center gap-3 rounded-[14px] px-[11px] text-sm leading-[1.2] focus-visible:outline focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-n-ring"
      :class="[
        hideTreeLine ? 'py-2.5' : 'py-2',
        active
          ? 'active w-full bg-n-c3 font-semibold shadow-nav-active ltr:rounded-r-none rtl:rounded-l-none'
          : 'w-[calc(100%-12px)] hover:bg-n-c1/55',
      ]"
    >
      <component
        :is="component"
        v-if="shouldRenderComponent"
        v-bind="{ label, icon, active, badgeCount }"
      />
      <template v-else>
        <span
          v-if="icon"
          class="size-4 grid flex-shrink-0 place-content-center rounded-full"
          :class="active ? 'text-n-brand' : 'opacity-70'"
        >
          <Icon :icon="icon" class="size-4 inline-block" />
        </span>
        <div class="flex-1 truncate min-w-0">{{ label }}</div>
        <span
          v-if="tag"
          class="text-[10px] leading-none font-bold uppercase tracking-wide text-black bg-[#c8f52d] rounded-full px-1.5 py-0.5"
        >
          {{ tag }}
        </span>
        <Icon
          v-if="locked"
          icon="i-lucide-lock"
          class="size-3.5 shrink-0 text-n-slate-10"
        />
        <SidebarUnreadBadge :count="badgeCount" :variant="badgeVariant" />
      </template>
    </component>
  </Policy>
</template>
