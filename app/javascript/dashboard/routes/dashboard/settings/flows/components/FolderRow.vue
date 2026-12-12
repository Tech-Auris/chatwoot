<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useToggle } from '@vueuse/core';
import Button from 'dashboard/components-next/button/Button.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import { BaseTableRow, BaseTableCell } from 'dashboard/components-next/table';

// A folder in the flows table: opens on click, renamed or deleted from its menu.
const props = defineProps({
  folder: { type: Object, required: true },
  itemsCount: { type: Number, default: 0 },
});

const emit = defineEmits(['open', 'action']);

const { t } = useI18n();
const [showMenu, toggleMenu] = useToggle();

const menuItems = computed(() => [
  {
    label: t('FLOWS.FOLDERS.RENAME'),
    action: 'rename',
    icon: 'i-lucide-pencil',
  },
  {
    label: t('FLOWS.FOLDERS.DELETE'),
    action: 'delete',
    icon: 'i-lucide-trash',
  },
]);

const onMenuAction = ({ action }) => {
  toggleMenu(false);
  emit('action', { action, folder: props.folder });
};
</script>

<template>
  <BaseTableRow :item="folder">
    <BaseTableCell class="w-full max-w-0">
      <button
        type="button"
        class="flex items-center w-full min-w-0 gap-2 !p-0 text-start"
        @click="emit('open', folder)"
      >
        <span class="i-lucide-folder size-4 shrink-0 text-n-slate-11" />
        <span class="flex flex-col min-w-0">
          <span class="truncate text-body-main text-n-slate-12">
            {{ folder.name }}
          </span>
          <span class="text-sm text-n-slate-11">
            {{ $t('FLOWS.FOLDERS.ITEMS', { n: itemsCount }, itemsCount) }}
          </span>
        </span>
      </button>
    </BaseTableCell>
    <BaseTableCell v-for="index in 4" :key="index" />
    <BaseTableCell align="end">
      <div
        v-on-clickaway="() => toggleMenu(false)"
        class="relative flex items-center justify-end"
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
          class="w-48 mt-1 ltr:right-0 rtl:left-0 top-full"
          @action="onMenuAction"
        />
      </div>
    </BaseTableCell>
  </BaseTableRow>
</template>
