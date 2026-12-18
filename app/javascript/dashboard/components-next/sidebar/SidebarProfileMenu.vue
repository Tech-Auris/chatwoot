<script setup>
import { computed } from 'vue';
import Auth from 'dashboard/api/auth';
import { useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import Avatar from 'next/avatar/Avatar.vue';
import SidebarProfileMenuStatus from './SidebarProfileMenuStatus.vue';
import {
  useRetrospective,
  RETROSPECTIVE_YEAR,
} from '../retrospective/useRetrospective';

import {
  DropdownContainer,
  DropdownBody,
  DropdownSeparator,
  DropdownItem,
} from 'next/dropdown-menu/base';
import CustomBrandPolicyWrapper from '../../components/CustomBrandPolicyWrapper.vue';

const emit = defineEmits(['close']);

defineOptions({
  inheritAttrs: false,
});

const { t } = useI18n();

const currentUser = useMapGetter('getCurrentUser');
const currentUserAvailability = useMapGetter('getCurrentUserAvailability');

const { isAvailable: isRetrospectiveAvailable, open: openRetrospective } =
  useRetrospective();

// Help items (support, docs, shortcuts, release notes) live in the help menu
// of the top bar; this one is about the person.
const menuItems = computed(() => {
  return [
    {
      show: isRetrospectiveAvailable.value,
      showOnCustomBrandedInstance: true,
      label: t('RETROSPECTIVE.MENU_ITEM', { year: RETROSPECTIVE_YEAR }),
      icon: 'i-lucide-sparkles',
      click: openRetrospective,
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.PROFILE_SETTINGS'),
      icon: 'i-lucide-user-pen',
      link: { name: 'profile_settings_index' },
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.APPEARANCE'),
      icon: 'i-lucide-palette',
      click: () => {
        const ninja = document.querySelector('ninja-keys');
        ninja.open({ parent: 'appearance_settings' });
      },
    },
    {
      show: currentUser.value.type === 'SuperAdmin',
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.SUPER_ADMIN_CONSOLE'),
      icon: 'i-lucide-castle',
      link: '/super_admin',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.LOGOUT'),
      icon: 'i-lucide-power',
      click: Auth.logout,
    },
  ];
});

const allowedMenuItems = computed(() => {
  return menuItems.value.filter(item => item.show);
});
</script>

<template>
  <DropdownContainer class="relative min-w-0" @close="emit('close')">
    <template #trigger="{ toggle, isOpen }">
      <button
        type="button"
        class="flex items-center gap-3 rounded-full cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-n-ring"
        :class="{ 'ring-2 ring-n-ring/40': isOpen }"
        :title="currentUser.available_name"
        @click="toggle"
      >
        <span class="hidden md:block text-sm truncate max-w-40 text-n-slate-11">
          {{ currentUser.available_name }}
        </span>
        <Avatar
          :size="32"
          :name="currentUser.available_name"
          :src="currentUser.avatar_url"
          :status="currentUserAvailability"
          class="flex-shrink-0"
          rounded-full
        />
      </button>
    </template>
    <DropdownBody class="z-50 w-80">
      <div class="px-2 pt-1 pb-2 min-w-0">
        <div class="text-sm font-medium leading-4 truncate text-n-slate-12">
          {{ currentUser.available_name }}
        </div>
        <div class="text-xs truncate text-n-slate-11">
          {{ currentUser.email }}
        </div>
      </div>
      <DropdownSeparator />
      <SidebarProfileMenuStatus />
      <DropdownSeparator />
      <template v-for="item in allowedMenuItems" :key="item.label">
        <CustomBrandPolicyWrapper
          :show-on-custom-branded-instance="item.showOnCustomBrandedInstance"
        >
          <DropdownItem v-if="item.show" v-bind="item" />
        </CustomBrandPolicyWrapper>
      </template>
    </DropdownBody>
  </DropdownContainer>
</template>
