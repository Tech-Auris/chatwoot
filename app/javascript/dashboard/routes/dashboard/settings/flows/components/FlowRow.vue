<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useToggle } from '@vueuse/core';
import { messageStamp } from 'shared/helpers/timeHelper';
import Button from 'dashboard/components-next/button/Button.vue';
import ToggleSwitch from 'dashboard/components-next/switch/Switch.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import { BaseTableRow, BaseTableCell } from 'dashboard/components-next/table';
import {
  executionsSummary,
  inboxSummary,
  totalExecutions,
  triggerSummary,
} from '../helpers';

const props = defineProps({
  flow: {
    type: Object,
    required: true,
  },
  inboxes: {
    type: Array,
    default: () => [],
  },
});

const emit = defineEmits(['edit', 'toggle', 'action']);

const { t } = useI18n();
const [showMenu, toggleMenu] = useToggle();

const isSystem = computed(() => Boolean(props.flow.system_key));
const isDraft = computed(() => props.flow.status === 'draft');

const description = computed(() =>
  isSystem.value
    ? props.flow.description || t('FLOWS.SYSTEM_DESCRIPTION')
    : props.flow.description
);

const isRunning = computed({
  get: () => ['active', 'testing'].includes(props.flow.status),
  set: () => emit('toggle', props.flow),
});

const statusLabel = computed(() =>
  t(`FLOWS.STATUS.${props.flow.status.toUpperCase()}`)
);

const updatedAt = computed(() =>
  props.flow.updated_at
    ? messageStamp(props.flow.updated_at, 'dd/MM/yyyy HH:mm')
    : ''
);

const menuItems = computed(() => {
  const { status } = props.flow;
  return [
    {
      label: t('FLOWS.ACTIONS.DUPLICATE'),
      action: 'duplicate',
      icon: 'i-lucide-copy',
    },
    {
      label: t('FLOWS.ACTIONS.EXPORT'),
      action: 'export',
      icon: 'i-lucide-download',
    },
    ...(['active', 'paused'].includes(status)
      ? [
          {
            label: t('FLOWS.ACTIONS.TEST'),
            action: 'test',
            icon: 'i-lucide-flask-conical',
          },
        ]
      : []),
    ...(status === 'testing'
      ? [
          {
            label: t('FLOWS.ACTIONS.ACTIVATE'),
            action: 'activate',
            icon: 'i-lucide-play',
          },
        ]
      : []),
    ...(totalExecutions(props.flow) > 0
      ? [
          {
            label: t('FLOWS.ACTIONS.STOP'),
            action: 'stop',
            icon: 'i-lucide-circle-stop',
          },
        ]
      : []),
    ...(isSystem.value
      ? []
      : [
          {
            label: t('FLOWS.ACTIONS.DELETE'),
            action: 'delete',
            icon: 'i-lucide-trash',
          },
        ]),
  ];
});

const onMenuAction = ({ action }) => {
  toggleMenu(false);
  emit('action', { action, flow: props.flow });
};
</script>

<template>
  <BaseTableRow :item="flow">
    <BaseTableCell class="max-w-0 w-full">
      <div class="flex flex-col min-w-0 gap-0.5">
        <div class="flex items-center gap-2 min-w-0">
          <span class="text-body-main text-n-slate-12 truncate">
            {{ flow.name }}
          </span>
          <span
            v-if="isSystem"
            class="text-xs px-1.5 py-0.5 rounded-md bg-n-blue-3 text-n-blue-11 whitespace-nowrap flex-shrink-0"
          >
            {{ $t('FLOWS.SYSTEM_BADGE') }}
          </span>
        </div>
        <span
          v-if="description"
          class="text-sm text-n-slate-11 line-clamp-2"
          :title="description"
        >
          {{ description }}
        </span>
      </div>
    </BaseTableCell>

    <BaseTableCell>
      <span class="text-sm text-n-slate-12 line-clamp-2 min-w-32">
        {{ triggerSummary(flow.trigger, t) }}
      </span>
    </BaseTableCell>

    <BaseTableCell>
      <span class="text-sm text-n-slate-11 line-clamp-2 min-w-24">
        {{ inboxSummary(flow.trigger, inboxes, t) }}
      </span>
    </BaseTableCell>

    <BaseTableCell align="center">
      <span class="text-sm text-n-slate-12">{{ flow.nodes_count || 0 }}</span>
    </BaseTableCell>

    <BaseTableCell>
      <span class="text-sm text-n-slate-12 whitespace-nowrap">
        {{ executionsSummary(flow, t) }}
      </span>
    </BaseTableCell>

    <BaseTableCell>
      <div
        class="flex items-center gap-2 whitespace-nowrap"
        :title="isDraft ? $t('FLOWS.STATUS.DRAFT_HINT') : ''"
      >
        <ToggleSwitch v-model="isRunning" :disabled="isDraft" />
        <span
          class="text-sm"
          :class="
            flow.status === 'testing' ? 'text-n-amber-11' : 'text-n-slate-11'
          "
        >
          {{ statusLabel }}
        </span>
      </div>
    </BaseTableCell>

    <BaseTableCell>
      <div class="flex flex-col whitespace-nowrap">
        <span class="text-sm text-n-slate-12">{{ updatedAt }}</span>
        <span v-if="flow.updated_by" class="text-xs text-n-slate-11">
          {{ $t('FLOWS.UPDATED_BY', { name: flow.updated_by.name }) }}
        </span>
      </div>
    </BaseTableCell>

    <BaseTableCell align="end">
      <div class="flex items-center justify-end gap-1">
        <Button
          v-tooltip.top="$t('FLOWS.ACTIONS.EDIT')"
          icon="i-lucide-pen"
          slate
          xs
          faded
          @click="emit('edit', flow)"
        />
        <div
          v-on-clickaway="() => toggleMenu(false)"
          class="relative flex items-center"
        >
          <Button
            v-tooltip.top="$t('FLOWS.ACTIONS.MORE')"
            icon="i-lucide-ellipsis-vertical"
            slate
            xs
            faded
            @click="toggleMenu()"
          />
          <DropdownMenu
            v-if="showMenu"
            :menu-items="menuItems"
            class="mt-1 ltr:right-0 rtl:left-0 top-full w-64"
            @action="onMenuAction"
          />
        </div>
      </div>
    </BaseTableCell>
  </BaseTableRow>
</template>
