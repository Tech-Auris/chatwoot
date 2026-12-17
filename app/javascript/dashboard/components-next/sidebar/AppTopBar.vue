<script setup>
import { useI18n } from 'vue-i18n';
import { provideDropdownTeleport } from 'next/dropdown-menu/base/provider.js';
import SidebarAccountSwitcher from './SidebarAccountSwitcher.vue';
import SidebarHelpMenu from './SidebarHelpMenu.vue';
import SidebarNotificationBell from './SidebarNotificationBell.vue';
import SidebarProfileMenu from './SidebarProfileMenu.vue';

// Global 64px bar over the content, like the Dashboard: the account (clinic)
// context on the left; help, notifications and the person on the right.
const emit = defineEmits([
  'toggleMobileSidebar',
  'openKeyShortcutModal',
  'showCreateAccountModal',
]);

const { t } = useI18n();

// Menus open on <body>, kept inside the viewport at the right edge.
provideDropdownTeleport();
</script>

<template>
  <header
    class="relative z-30 flex h-16 flex-shrink-0 items-center gap-3 border-b border-n-weak bg-n-c3 px-4 sm:px-6"
  >
    <button
      type="button"
      class="grid size-9 flex-shrink-0 place-content-center rounded-lg text-n-slate-11 hover:bg-n-alpha-2 md:hidden"
      :title="t('SIDEBAR.OPEN_MENU')"
      :aria-label="t('SIDEBAR.OPEN_MENU')"
      @click="emit('toggleMobileSidebar')"
    >
      <span class="i-lucide-menu size-5" />
    </button>
    <div class="flex min-w-0 items-center gap-2">
      <SidebarAccountSwitcher
        @show-create-account-modal="emit('showCreateAccountModal')"
      />
      <!-- Room for the next context selectors (e.g. the clinic unit) -->
      <slot name="context" />
    </div>
    <div class="flex items-center gap-3 ltr:ml-auto rtl:mr-auto">
      <!-- First on the right: the most important action of the moment
           (e.g. the clinic's "Cadastro essencial X de 4" pill) -->
      <slot name="actions" />
      <SidebarHelpMenu
        @open-key-shortcut-modal="emit('openKeyShortcutModal')"
      />
      <SidebarNotificationBell />
      <SidebarProfileMenu />
    </div>
  </header>
</template>
