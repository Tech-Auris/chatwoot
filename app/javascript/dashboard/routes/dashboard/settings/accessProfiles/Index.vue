<script setup>
import StickyFooter from 'dashboard/components-next/sticky-footer/StickyFooter.vue';
import { computed, nextTick, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { getCurrentAccount } from 'dashboard/helper/permissionsHelper';
import { useVirtualClinicConfig } from 'dashboard/routes/dashboard/virtualClinic/composables/useVirtualClinicConfig';

import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import {
  BASE_ROLES,
  defaultProfileReadOnly,
  capabilityKey,
  groupedCapabilities,
  missingRequirements,
  valuesFor,
} from './helpers';

const { t } = useI18n();
const store = useStore();
const route = useRoute();

const profiles = useMapGetter('accessProfiles/getAccessProfiles');
const catalog = useMapGetter('accessProfiles/getCatalog');
const uiFlags = useMapGetter('accessProfiles/getUIFlags');
const currentUser = useMapGetter('getCurrentUser');
const accountId = useMapGetter('getCurrentAccountId');

// What the right side shows: a profile (default or custom) or a new one.
const selection = ref({ kind: 'profile', id: null });
const form = ref({ name: '', description: '', base_role: 'agent', values: {} });
const showDeletePopup = ref(false);

const currentAccount = computed(() =>
  getCurrentAccount(currentUser.value, accountId.value)
);

// The profile the current member holds: nobody changes their own access.
const heldProfileId = computed(() => currentAccount.value?.access_profile_id);

// Administrators have no profile, so they get the default ones first in the list.
const defaultProfiles = computed(() =>
  profiles.value.filter(profile => profile.default)
);
const customProfiles = computed(() =>
  profiles.value.filter(profile => !profile.default)
);

const selectedProfile = computed(() =>
  selection.value.kind === 'profile'
    ? profiles.value.find(profile => profile.id === selection.value.id)
    : null
);

const isNew = computed(() => selection.value.kind === 'new');
const isReadOnly = computed(
  () =>
    !!selectedProfile.value &&
    (selectedProfile.value.id === heldProfileId.value ||
      defaultProfileReadOnly(selectedProfile.value, currentAccount.value?.role))
);

const roleLabel = role => t(`ACCESS_PROFILES.ROLES.${role.toUpperCase()}`);
// The AI teammates carry the name the clinic gave them: "Conversar com a Secretária (Clara)".
const AI_TEAM_PREFIX = 'ai_team.';
const { configs: clinicConfigs, load: loadClinicConfig } =
  useVirtualClinicConfig();
const teamNames = computed(() =>
  Object.fromEntries(
    (clinicConfigs.value[accountId.value]?.members || []).map(member => [
      member.persona,
      member.name,
    ])
  )
);
const capabilityLabel = key => {
  const label = t(`ACCESS_PROFILES.CAPABILITIES.${capabilityKey(key)}`);
  const name =
    key.startsWith(AI_TEAM_PREFIX) &&
    teamNames.value[key.slice(AI_TEAM_PREFIX.length)];
  return name ? `${label} (${name})` : label;
};

const groups = computed(() =>
  groupedCapabilities(
    catalog.value.groups,
    catalog.value.capabilities,
    form.value.base_role
  )
);

const fillForm = ({ name = '', description = '', baseRole, permissions }) => {
  form.value = {
    name,
    description: description || '',
    base_role: baseRole,
    values: valuesFor(catalog.value.capabilities, baseRole, permissions),
  };
};

const selectProfile = profile => {
  selection.value = { kind: 'profile', id: profile.id };
  fillForm({
    name: profile.name,
    description: profile.description,
    baseRole: profile.base_role,
    permissions: profile.permissions,
  });
};

// A new profile always starts from what is on screen: a base role or another profile.
const duplicate = () => {
  const name = selectedProfile.value
    ? t('ACCESS_PROFILES.COPY_NAME', { name: form.value.name })
    : '';
  selection.value = { kind: 'new' };
  form.value = { ...form.value, name, values: { ...form.value.values } };
};

const selectDefault = role => {
  const profile = defaultProfiles.value.find(item => item.base_role === role);
  if (profile) selectProfile(profile);
};

const newProfile = () => {
  selection.value = { kind: 'new' };
  fillForm({ baseRole: 'agent' });
};

const changeBaseRole = role => {
  fillForm({ ...form.value, baseRole: role });
};

const blockedBy = capability =>
  missingRequirements(capability, form.value.values);

const requirementsMessage = capability =>
  t('ACCESS_PROFILES.EDITOR.REQUIRES', {
    names: blockedBy(capability).map(capabilityLabel).join(', '),
  });

const save = async () => {
  const payload = {
    name: form.value.name,
    description: form.value.description,
    base_role: form.value.base_role,
    permissions: form.value.values,
  };
  try {
    if (isNew.value) {
      const profile = await store.dispatch('accessProfiles/create', payload);
      selection.value = { kind: 'profile', id: profile.id };
    } else {
      await store.dispatch('accessProfiles/update', {
        id: selectedProfile.value.id,
        ...payload,
      });
    }
    useAlert(t('ACCESS_PROFILES.EDITOR.SAVE_SUCCESS'));
  } catch (error) {
    useAlert(error.message || t('ACCESS_PROFILES.EDITOR.SAVE_ERROR'));
  }
};

const deleteMessage = computed(() => {
  const count = selectedProfile.value?.members_count || 0;
  return t('ACCESS_PROFILES.DELETE.MESSAGE', { n: count }, count);
});

const confirmDeletion = async () => {
  showDeletePopup.value = false;
  try {
    await store.dispatch('accessProfiles/delete', selectedProfile.value.id);
    useAlert(t('ACCESS_PROFILES.DELETE.SUCCESS'));
    selectDefault('manager');
  } catch (error) {
    useAlert(error.message || t('ACCESS_PROFILES.DELETE.ERROR'));
  }
};

const itemClass = active =>
  active
    ? 'bg-n-alpha-2 text-n-slate-12'
    : 'text-n-slate-11 hover:bg-n-alpha-1';

onMounted(async () => {
  await Promise.all([
    store.dispatch('accessProfiles/get'),
    store.dispatch('accessProfiles/getCatalog'),
  ]);
  selectDefault('manager');
  if (catalog.value.groups?.includes('ai_team')) {
    loadClinicConfig(accountId.value).catch(() => {});
  }
  // The Clínica virtual links here with #ai_team: go straight to that block.
  if (route.hash) {
    await nextTick();
    document
      .getElementById(route.hash.slice(1))
      ?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  }
});
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching && !profiles.length"
    :loading-message="t('ACCESS_PROFILES.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="t('ACCESS_PROFILES.HEADER.TITLE')"
        :description="t('ACCESS_PROFILES.HEADER.DESCRIPTION')"
      >
        <template #actions>
          <Button
            :label="t('ACCESS_PROFILES.NEW')"
            size="sm"
            @click="newProfile"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <div class="flex flex-col md:flex-row gap-6">
        <nav
          class="flex flex-col gap-1 md:w-64 shrink-0 self-start p-2 rounded-card border border-n-weak bg-n-card shadow-card"
        >
          <template
            v-for="section in [
              { key: 'BASE', items: defaultProfiles },
              { key: 'CUSTOM', items: customProfiles },
            ]"
            :key="section.key"
          >
            <span
              class="px-3 pt-4 pb-1 text-xs font-medium uppercase text-n-slate-10 first:pt-1"
            >
              {{ t(`ACCESS_PROFILES.LIST.${section.key}`) }}
            </span>
            <p
              v-if="!section.items.length"
              class="px-3 text-sm text-n-slate-11"
            >
              {{ t('ACCESS_PROFILES.LIST.EMPTY') }}
            </p>
            <button
              v-for="profile in section.items"
              :key="profile.id"
              type="button"
              class="flex flex-col items-start gap-0.5 px-3 py-2 rounded-lg text-sm text-left"
              :class="itemClass(selection.id === profile.id)"
              @click="selectProfile(profile)"
            >
              <span class="text-n-slate-12">{{ profile.name }}</span>
              <span class="text-xs text-n-slate-11">
                {{ roleLabel(profile.base_role) }} ·
                {{
                  t(
                    'ACCESS_PROFILES.LIST.MEMBERS',
                    { n: profile.members_count },
                    profile.members_count
                  )
                }}
              </span>
            </button>
          </template>
        </nav>

        <section class="flex-1 min-w-0 flex flex-col gap-5">
          <div class="flex items-start justify-between gap-3">
            <div class="flex flex-col gap-1">
              <h2
                class="mb-0 flex items-center gap-2 font-display text-lg font-bold text-n-slate-12"
              >
                {{
                  isNew
                    ? t('ACCESS_PROFILES.EDITOR.NEW_TITLE')
                    : selectedProfile?.name
                }}
                <span
                  v-if="selectedProfile?.default"
                  class="px-2 py-0.5 text-xs font-medium rounded-full bg-n-alpha-2 text-n-slate-11"
                >
                  {{ t('ACCESS_PROFILES.EDITOR.DEFAULT_BADGE') }}
                </span>
              </h2>
              <p
                v-if="selectedProfile?.default"
                class="text-sm text-n-slate-11"
              >
                {{ t('ACCESS_PROFILES.EDITOR.DEFAULT_HINT') }}
              </p>
              <p v-if="isReadOnly" class="text-sm text-n-slate-11">
                {{
                  selectedProfile?.id === heldProfileId
                    ? t('ACCESS_PROFILES.EDITOR.OWN_PROFILE')
                    : t('ACCESS_PROFILES.EDITOR.DEFAULT_MANAGER_ADMIN_ONLY')
                }}
              </p>
            </div>
            <div v-if="!isNew" class="flex gap-2 shrink-0">
              <Button
                :label="t('ACCESS_PROFILES.EDITOR.DUPLICATE')"
                icon="i-lucide-copy"
                size="sm"
                slate
                faded
                @click="duplicate"
              />
              <Button
                v-if="
                  selectedProfile && !selectedProfile.default && !isReadOnly
                "
                :label="t('ACCESS_PROFILES.DELETE.BUTTON')"
                icon="i-lucide-trash-2"
                size="sm"
                ruby
                faded
                @click="showDeletePopup = true"
              />
            </div>
          </div>

          <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
            <Input
              v-model="form.name"
              :label="t('ACCESS_PROFILES.EDITOR.NAME')"
              :placeholder="t('ACCESS_PROFILES.EDITOR.NAME_PLACEHOLDER')"
              :disabled="isReadOnly"
            />
            <label class="flex flex-col gap-1 text-sm text-n-slate-12">
              {{ t('ACCESS_PROFILES.EDITOR.BASE_ROLE') }}
              <select
                :value="form.base_role"
                :disabled="!isNew"
                class="!mb-0"
                @change="changeBaseRole($event.target.value)"
              >
                <option v-for="role in BASE_ROLES" :key="role" :value="role">
                  {{ roleLabel(role) }}
                </option>
              </select>
            </label>
            <TextArea
              v-model="form.description"
              class="md:col-span-2"
              :label="t('ACCESS_PROFILES.EDITOR.DESCRIPTION')"
              :disabled="isReadOnly"
            />
          </div>

          <div
            v-for="entry in groups"
            :id="entry.group"
            :key="entry.group"
            class="flex flex-col gap-2 scroll-mt-4"
          >
            <h3 class="text-xs font-semibold uppercase text-n-slate-11">
              {{ t(`ACCESS_PROFILES.GROUPS.${entry.group.toUpperCase()}`) }}
            </h3>
            <div
              class="flex flex-col divide-y divide-n-weak border border-n-weak rounded-card bg-n-card shadow-card"
            >
              <label
                v-for="capability in entry.capabilities"
                :key="capability.key"
                class="flex items-start gap-3 px-4 py-3"
              >
                <Checkbox
                  v-model="form.values[capability.key]"
                  class="mt-0.5"
                  :disabled="isReadOnly || blockedBy(capability).length > 0"
                />
                <span class="flex flex-col gap-0.5">
                  <span class="text-sm text-n-slate-12">
                    {{ capabilityLabel(capability.key) }}
                  </span>
                  <span
                    v-if="blockedBy(capability).length"
                    class="text-xs text-n-slate-11"
                  >
                    {{ requirementsMessage(capability) }}
                  </span>
                </span>
              </label>
            </div>
          </div>

          <StickyFooter
            v-if="!isReadOnly"
            class="!px-0"
            :always-enabled="!!form.name.trim()"
            :is-saving="uiFlags.isSaving"
            :save-label="t('ACCESS_PROFILES.EDITOR.SAVE')"
            @save="save"
          />
        </section>
      </div>
    </template>

    <woot-delete-modal
      v-model:show="showDeletePopup"
      :on-close="() => (showDeletePopup = false)"
      :on-confirm="confirmDeletion"
      :title="t('ACCESS_PROFILES.DELETE.TITLE')"
      :message="deleteMessage"
      :confirm-text="t('ACCESS_PROFILES.DELETE.CONFIRM')"
      :reject-text="t('ACCESS_PROFILES.DELETE.CANCEL')"
    />
  </SettingsLayout>
</template>
