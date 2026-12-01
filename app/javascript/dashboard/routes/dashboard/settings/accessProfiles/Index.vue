<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { getCurrentAccount } from 'dashboard/helper/permissionsHelper';

import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import {
  BASE_ROLES,
  capabilityKey,
  groupedCapabilities,
  missingRequirements,
  valuesFor,
} from './helpers';

const FIXED_PROFILES = ['administrator', 'manager', 'agent'];

const { t } = useI18n();
const store = useStore();

const profiles = useMapGetter('accessProfiles/getAccessProfiles');
const catalog = useMapGetter('accessProfiles/getCatalog');
const uiFlags = useMapGetter('accessProfiles/getUIFlags');
const currentUser = useMapGetter('getCurrentUser');
const accountId = useMapGetter('getCurrentAccountId');

// What the right side shows: a fixed base profile, a custom profile or a new one.
const selection = ref({ kind: 'base', role: 'administrator' });
const form = ref({ name: '', description: '', base_role: 'agent', values: {} });
const showDeletePopup = ref(false);

// The profile the current member holds: nobody changes their own access.
const heldProfileId = computed(
  () => getCurrentAccount(currentUser.value, accountId.value)?.access_profile_id
);

const selectedProfile = computed(() =>
  selection.value.kind === 'profile'
    ? profiles.value.find(profile => profile.id === selection.value.id)
    : null
);

const isAdministrator = computed(
  () =>
    selection.value.kind === 'base' && selection.value.role === 'administrator'
);
const isNew = computed(() => selection.value.kind === 'new');
const isReadOnly = computed(
  () =>
    selection.value.kind === 'base' ||
    selectedProfile.value?.id === heldProfileId.value
);

const roleLabel = role => t(`ACCESS_PROFILES.ROLES.${role.toUpperCase()}`);
const capabilityLabel = key =>
  t(`ACCESS_PROFILES.CAPABILITIES.${capabilityKey(key)}`);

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

const selectBase = role => {
  selection.value = { kind: 'base', role };
  if (role !== 'administrator') fillForm({ baseRole: role });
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

const newProfile = () => {
  selectBase('agent');
  duplicate();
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
    selectBase('administrator');
  } catch (error) {
    useAlert(error.message || t('ACCESS_PROFILES.DELETE.ERROR'));
  }
};

const itemClass = active =>
  active
    ? 'bg-n-alpha-2 text-n-slate-12'
    : 'text-n-slate-11 hover:bg-n-alpha-1';

onMounted(() => {
  store.dispatch('accessProfiles/get');
  store.dispatch('accessProfiles/getCatalog');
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
      <div class="flex flex-col md:flex-row gap-6 border-t border-n-weak pt-4">
        <nav class="flex flex-col gap-1 md:w-64 shrink-0">
          <span class="px-3 py-1 text-xs font-medium uppercase text-n-slate-10">
            {{ t('ACCESS_PROFILES.LIST.BASE') }}
          </span>
          <button
            v-for="role in FIXED_PROFILES"
            :key="role"
            type="button"
            class="flex items-center justify-between gap-2 px-3 py-2 rounded-lg text-sm text-left"
            :class="
              itemClass(selection.kind === 'base' && selection.role === role)
            "
            @click="selectBase(role)"
          >
            <span>{{ roleLabel(role) }}</span>
            <span class="i-lucide-lock size-3.5 text-n-slate-10" />
          </button>

          <span
            class="px-3 pt-4 pb-1 text-xs font-medium uppercase text-n-slate-10"
          >
            {{ t('ACCESS_PROFILES.LIST.CUSTOM') }}
          </span>
          <p v-if="!profiles.length" class="px-3 text-sm text-n-slate-11">
            {{ t('ACCESS_PROFILES.LIST.EMPTY') }}
          </p>
          <button
            v-for="profile in profiles"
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
        </nav>

        <section class="flex-1 min-w-0 flex flex-col gap-5">
          <p
            v-if="isAdministrator"
            class="p-4 rounded-xl bg-n-alpha-1 text-sm text-n-slate-11"
          >
            {{ t('ACCESS_PROFILES.EDITOR.ADMINISTRATOR') }}
          </p>

          <template v-else>
            <div class="flex items-start justify-between gap-3">
              <div class="flex flex-col gap-1">
                <h2 class="text-base font-semibold text-n-slate-12">
                  {{
                    isNew
                      ? t('ACCESS_PROFILES.EDITOR.NEW_TITLE')
                      : selectedProfile?.name || roleLabel(selection.role)
                  }}
                </h2>
                <p
                  v-if="selection.kind === 'base'"
                  class="text-sm text-n-slate-11"
                >
                  {{ t('ACCESS_PROFILES.EDITOR.BASE_HINT') }}
                </p>
                <p v-else-if="isReadOnly" class="text-sm text-n-slate-11">
                  {{ t('ACCESS_PROFILES.EDITOR.OWN_PROFILE') }}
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
                  v-if="selectedProfile && !isReadOnly"
                  :label="t('ACCESS_PROFILES.DELETE.BUTTON')"
                  icon="i-lucide-trash-2"
                  size="sm"
                  ruby
                  faded
                  @click="showDeletePopup = true"
                />
              </div>
            </div>

            <div
              v-if="selection.kind !== 'base'"
              class="grid grid-cols-1 md:grid-cols-2 gap-4"
            >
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
              :key="entry.group"
              class="flex flex-col gap-2"
            >
              <h3 class="text-xs font-semibold uppercase text-n-slate-11">
                {{ t(`ACCESS_PROFILES.GROUPS.${entry.group.toUpperCase()}`) }}
              </h3>
              <div
                class="flex flex-col divide-y divide-n-weak border border-n-weak rounded-xl"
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

            <div v-if="!isReadOnly" class="flex justify-end">
              <Button
                :label="t('ACCESS_PROFILES.EDITOR.SAVE')"
                :disabled="!form.name.trim() || uiFlags.isSaving"
                :is-loading="uiFlags.isSaving"
                @click="save"
              />
            </div>
          </template>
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
