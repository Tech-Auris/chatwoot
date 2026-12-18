<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useToggle } from '@vueuse/core';
import { messageStamp } from 'shared/helpers/timeHelper';
import Button from 'dashboard/components-next/button/Button.vue';
import ToggleSwitch from 'dashboard/components-next/switch/Switch.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import { BaseTableRow, BaseTableCell } from 'dashboard/components-next/table';
import { inboxSummary, totalExecutions, triggerSummary } from '../helpers';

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

const emit = defineEmits(['edit', 'toggle', 'action', 'tag']);

const { t } = useI18n();
const [showMenu, toggleMenu] = useToggle();

const isDraft = computed(() => props.flow.status === 'draft');
const isArchived = computed(() => Boolean(props.flow.archived_at));

const isRunning = computed({
  get: () => ['active', 'testing'].includes(props.flow.status),
  set: () => emit('toggle', props.flow),
});

const isAutoPaused = computed(
  () => props.flow.status === 'paused' && Boolean(props.flow.auto_paused_reason)
);

const statusLabel = computed(() =>
  isAutoPaused.value
    ? t('FLOWS.STATUS.AUTO_PAUSED')
    : t(`FLOWS.STATUS.${props.flow.status.toUpperCase()}`)
);

const updatedAt = computed(() =>
  props.flow.updated_at
    ? messageStamp(props.flow.updated_at, 'dd/MM/yyyy HH:mm')
    : ''
);

// Like n8n: a flow is archived, not deleted; an archived one is unarchived or deleted for good.
const archivedMenuItems = () => [
  {
    label: t('FLOWS.ACTIONS.UNARCHIVE'),
    action: 'unarchive',
    icon: 'i-lucide-archive-restore',
  },
  {
    label: t('FLOWS.ACTIONS.EXPORT'),
    action: 'export',
    icon: 'i-lucide-download',
  },
  {
    label: t('FLOWS.ACTIONS.DELETE'),
    action: 'delete',
    icon: 'i-lucide-trash',
  },
];

const menuItems = computed(() => {
  if (isArchived.value) return archivedMenuItems();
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
    {
      label: t('FLOWS.ACTIONS.MOVE'),
      action: 'move',
      icon: 'i-lucide-folder-input',
    },
    {
      label: t('FLOWS.ACTIONS.ARCHIVE'),
      action: 'archive',
      icon: 'i-lucide-archive',
    },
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
        <span class="text-body-main text-n-slate-12 truncate">
          {{ flow.name }}
        </span>
        <span
          v-if="flow.description"
          class="text-sm text-n-slate-11 line-clamp-2"
          :title="flow.description"
        >
          {{ flow.description }}
        </span>
        <div v-if="flow.tags?.length" class="flex flex-wrap gap-1 mt-1">
          <button
            v-for="tag in flow.tags"
            :key="tag"
            type="button"
            class="!px-1.5 !py-0 text-xs border !rounded-md border-n-weak bg-n-alpha-1 text-n-slate-11 hover:text-n-slate-12"
            :title="$t('FLOWS.FILTERS.BY_TAG', { tag })"
            @click="emit('tag', tag)"
          >
            {{ tag }}
          </button>
        </div>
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

    <BaseTableCell>
      <div
        class="flex items-center gap-2 whitespace-nowrap"
        :title="isDraft ? $t('FLOWS.STATUS.DRAFT_HINT') : ''"
      >
        <span
          v-if="isArchived"
          class="flex items-center gap-1 px-2 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11"
          data-test="archived-badge"
        >
          <span class="i-lucide-archive size-3" />
          {{ $t('FLOWS.STATUS.ARCHIVED') }}
        </span>
        <template v-else>
          <ToggleSwitch v-model="isRunning" :disabled="isDraft" />
          <span
            v-if="isAutoPaused"
            class="flex items-center gap-1 text-sm text-n-ruby-11"
            :title="$t('FLOWS.STATUS.AUTO_PAUSED_HINT')"
            data-test="auto-paused-badge"
          >
            <span class="i-lucide-triangle-alert size-3.5" />
            {{ statusLabel }}
          </span>
          <span
            v-else
            class="text-sm"
            :class="
              flow.status === 'testing' ? 'text-n-amber-11' : 'text-n-slate-11'
            "
          >
            {{ statusLabel }}
          </span>
        </template>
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
