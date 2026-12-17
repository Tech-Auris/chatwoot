<script setup>
import { computed, ref } from 'vue';
import { useAccount } from 'dashboard/composables/useAccount';
import { useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import ButtonNext from 'next/button/Button.vue';
import Icon from 'next/icon/Icon.vue';

import {
  DropdownContainer,
  DropdownBody,
  DropdownSection,
  DropdownItem,
} from 'next/dropdown-menu/base';

const emit = defineEmits(['showCreateAccountModal']);

const { t } = useI18n();
const { accountId, currentAccount } = useAccount();
const currentUser = useMapGetter('getCurrentUser');
const globalConfig = useMapGetter('globalConfig/get');

const userAccounts = useMapGetter('getUserAccounts');

const searchQuery = ref('');
const searchInputRef = ref(null);

const showAccountSwitcher = computed(
  () => userAccounts.value.length > 1 && currentAccount.value.name
);

const sortedCurrentUserAccounts = computed(() => {
  return [...(currentUser.value.accounts || [])].sort((a, b) =>
    a.name.localeCompare(b.name)
  );
});

const filteredAccounts = computed(() => {
  const query = searchQuery.value.trim().toLowerCase();
  if (!query) return sortedCurrentUserAccounts.value;
  return sortedCurrentUserAccounts.value.filter(account => {
    const nameMatches = account.name.toLowerCase().includes(query);
    const idMatches = String(account.id).includes(query);
    return nameMatches || idMatches;
  });
});

const onChangeAccount = newId => {
  const accountUrl = `/app/accounts/${newId}/home`;
  window.location.href = accountUrl;
};

const emitNewAccount = () => {
  emit('showCreateAccountModal');
};
</script>

<template>
  <DropdownContainer @close="searchQuery = ''">
    <template #trigger="{ toggle, isOpen }">
      <!-- The account is the clinic context, on the left of the top bar -->
      <button
        id="sidebar-account-switcher"
        type="button"
        :data-account-id="accountId"
        aria-haspopup="listbox"
        aria-controls="account-options"
        :title="currentAccount.name"
        class="flex h-9 w-[150px] sm:w-[220px] items-center justify-between gap-1 rounded-lg border border-n-weak bg-n-alpha-1 px-3 text-sm transition-colors"
        :class="[
          isOpen && 'bg-n-alpha-2',
          showAccountSwitcher
            ? 'hover:bg-n-alpha-2 cursor-pointer'
            : 'cursor-default',
        ]"
        @click="() => showAccountSwitcher && toggle()"
      >
        <span
          class="text-sm leading-5 text-n-slate-12 truncate"
          aria-live="polite"
        >
          {{ currentAccount.name }}
        </span>

        <span
          v-if="showAccountSwitcher"
          aria-hidden="true"
          class="i-lucide-chevrons-up-down size-4 text-n-slate-10 flex-shrink-0"
        />
      </button>
    </template>
    <DropdownBody
      v-if="showAccountSwitcher"
      class="min-w-80 z-50 max-h-[80vh] overflow-y-auto"
    >
      <div class="px-2 pt-2 pb-1">
        <label
          class="flex gap-2 items-center px-2 py-1 w-full h-7 rounded-lg outline outline-1 outline-n-weak bg-n-button-color transition-all duration-100 ease-out focus-within:outline-n-brand"
        >
          <span
            aria-hidden="true"
            class="flex-shrink-0 i-lucide-search size-4 text-n-slate-10"
          />
          <input
            ref="searchInputRef"
            v-model="searchQuery"
            type="text"
            autofocus
            :placeholder="
              t('SIDEBAR_ITEMS.ACCOUNT_SWITCHER_SEARCH_PLACEHOLDER')
            "
            :aria-label="t('SIDEBAR_ITEMS.ACCOUNT_SWITCHER_SEARCH_PLACEHOLDER')"
            class="reset-base flex-grow text-sm bg-transparent text-n-slate-12 placeholder:text-n-slate-10 outline-none border-0 p-0 h-auto"
            @keydown.esc.stop="searchQuery = ''"
          />
        </label>
      </div>
      <div
        v-if="filteredAccounts.length === 0"
        class="px-4 py-3 text-sm text-n-slate-11 text-center"
      >
        {{ t('SIDEBAR_ITEMS.ACCOUNT_SWITCHER_NO_RESULTS') }}
      </div>
      <DropdownSection
        v-if="filteredAccounts.length > 0"
        :title="t('SIDEBAR_ITEMS.SWITCH_ACCOUNT')"
      >
        <DropdownItem
          v-for="account in filteredAccounts"
          :id="`account-${account.id}`"
          :key="account.id"
          class="cursor-pointer"
          @click="onChangeAccount(account.id)"
        >
          <template #label>
            <div
              :for="account.name"
              class="text-left rtl:text-right flex gap-2 items-center"
            >
              <span
                class="text-n-slate-12 max-w-36 truncate min-w-0"
                :title="account.name"
              >
                {{ account.name }}
              </span>
              <div class="flex-shrink-0 w-px h-3 bg-n-strong" />
              <span
                class="text-n-slate-11 max-w-24 truncate capitalize"
                :title="account.name"
              >
                {{
                  account.custom_role_id
                    ? account.custom_role.name
                    : account.role
                }}
              </span>
            </div>
            <Icon
              v-show="account.id === accountId"
              icon="i-lucide-check"
              class="text-n-teal-11 size-5"
            />
          </template>
        </DropdownItem>
      </DropdownSection>
      <DropdownItem v-if="globalConfig.createNewAccountFromDashboard">
        <ButtonNext
          color="slate"
          variant="faded"
          class="w-full"
          size="sm"
          @click="emitNewAccount"
        >
          {{ t('CREATE_ACCOUNT.NEW_ACCOUNT') }}
        </ButtonNext>
      </DropdownItem>
    </DropdownBody>
  </DropdownContainer>
</template>
