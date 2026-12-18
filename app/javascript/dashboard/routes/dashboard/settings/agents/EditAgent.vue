<script setup>
import { ref, computed, onMounted, watch } from 'vue';
import { useVuelidate } from '@vuelidate/core';
import { required, minLength } from '@vuelidate/validators';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import AgentMembershipsFields from './AgentMembershipsFields.vue';
import AgentPasswordFields from './AgentPasswordFields.vue';
import { useAgentRoles } from './useAgentRoles';
import AgentAccessProfileField from './AgentAccessProfileField.vue';
import AgentAPI from 'dashboard/api/agents';
import Auth from '../../../../api/auth';
import wootConstants from 'dashboard/constants/globals';

const props = defineProps({
  id: {
    type: Number,
    required: true,
  },
  name: {
    type: String,
    required: true,
  },
  email: {
    type: String,
    default: '',
  },
  type: {
    type: String,
    default: '',
  },
  availability: {
    type: String,
    default: '',
  },
  provider: {
    type: String,
    default: '',
  },
  customRoleId: {
    type: Number,
    default: null,
  },
  accessProfileId: {
    type: Number,
    default: null,
  },
  // The job in the clinic (Auris Agents Equipe list).
  title: {
    type: String,
    default: '',
  },
});

const emit = defineEmits(['close']);

const { AVAILABILITY_STATUS_KEYS } = wootConstants;

const store = useStore();

// Starts from the inboxes and teams the agent is already in. Until they
// arrive nothing is sent, so a failed read never empties them.
const inboxIds = ref([]);
const teamIds = ref([]);
const membershipsLoaded = ref(false);

onMounted(async () => {
  const { data } = await AgentAPI.memberships(props.id);
  inboxIds.value = data.inbox_ids;
  teamIds.value = data.team_ids;
  membershipsLoaded.value = true;
});
const { t } = useI18n();

const agentName = ref(props.name);
const agentAvailability = ref(props.availability);
const selectedRoleId = ref(props.customRoleId || props.type);
const agentCredentials = ref({ email: props.email });
const password = ref('');
const passwordConfirmation = ref('');
const accessProfileId = ref(props.accessProfileId || '');
const jobTitle = ref(props.title || '');
// Only accounts with Auris Agents show the job title.
const accountGetter = useMapGetter('accounts/getAccount');
const accountId = useMapGetter('getCurrentAccountId');
const showsJobTitle = computed(
  () => accountGetter.value(accountId.value)?.virtual_clinic_enabled === true
);
const currentUserId = useMapGetter('getCurrentUserID');

const rules = {
  agentName: { required, minLength: minLength(1) },
  selectedRoleId: { required },
  agentAvailability: { required },
};

const v$ = useVuelidate(rules, {
  agentName,
  selectedRoleId,
  agentAvailability,
});

const pageTitle = computed(
  () => `${t('AGENT_MGMT.EDIT.TITLE')} - ${props.name}`
);

const uiFlags = useMapGetter('agents/getUIFlags');
const { roles: assignableRoles } = useAgentRoles();
// A professional login keeps its role here: it is given and removed on the
// professional's Acesso tab (Configurações › Clínica), linked to the record.
const roles = computed(() =>
  props.type === 'professional'
    ? [
        {
          id: 'professional',
          name: 'professional',
          label: t('AGENT_MGMT.AGENT_TYPES.PROFESSIONAL'),
        },
      ]
    : assignableRoles.value
);

const selectedRole = computed(() =>
  roles.value.find(
    role =>
      role.id === selectedRoleId.value || role.name === selectedRoleId.value
  )
);

// A profile belongs to one base role, so another role starts again from its default.
watch(selectedRoleId, () => {
  accessProfileId.value = '';
});

const statusList = computed(() => {
  return [
    t('PROFILE_SETTINGS.FORM.AVAILABILITY.STATUS.ONLINE'),
    t('PROFILE_SETTINGS.FORM.AVAILABILITY.STATUS.BUSY'),
    t('PROFILE_SETTINGS.FORM.AVAILABILITY.STATUS.OFFLINE'),
  ];
});

const availabilityStatuses = computed(() =>
  statusList.value.map((statusLabel, index) => ({
    label: statusLabel,
    value: AVAILABILITY_STATUS_KEYS[index],
    disabled: props.availability === AVAILABILITY_STATUS_KEYS[index],
  }))
);

const editAgent = async () => {
  v$.value.$touch();
  if (v$.value.$invalid) return;

  try {
    const payload = {
      id: props.id,
      name: agentName.value,
      availability: agentAvailability.value,
    };
    if (showsJobTitle.value) payload.title = jobTitle.value.trim();
    if (membershipsLoaded.value) {
      payload.inbox_ids = inboxIds.value;
      payload.team_ids = teamIds.value;
    }

    if (selectedRole.value.name.startsWith('custom_')) {
      payload.custom_role_id = selectedRole.value.id;
    } else {
      payload.role = selectedRole.value.name;
      payload.custom_role_id = null;
      if (
        !['administrator', 'professional'].includes(payload.role) &&
        props.id !== currentUserId.value
      ) {
        payload.access_profile_id = accessProfileId.value;
      }
    }

    if (password.value) {
      payload.password = password.value;
      payload.password_confirmation = passwordConfirmation.value;
    }

    await store.dispatch('agents/update', payload);
    useAlert(t('AGENT_MGMT.EDIT.API.SUCCESS_MESSAGE'));
    emit('close');
  } catch (error) {
    const { error: message, message: invalidMessage } =
      error?.response?.data || {};
    useAlert(
      message || invalidMessage || t('AGENT_MGMT.EDIT.API.ERROR_MESSAGE')
    );
  }
};

const resetPassword = async () => {
  try {
    await Auth.resetPassword(agentCredentials.value);
    useAlert(t('AGENT_MGMT.EDIT.PASSWORD_RESET.ADMIN_SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('AGENT_MGMT.EDIT.PASSWORD_RESET.ERROR_MESSAGE'));
  }
};
</script>

<template>
  <div class="flex flex-col h-auto overflow-auto">
    <woot-modal-header :header-title="pageTitle" />
    <form class="w-full" @submit.prevent="editAgent">
      <div class="w-full">
        <label :class="{ error: v$.agentName.$error }">
          {{ $t('AGENT_MGMT.EDIT.FORM.NAME.LABEL') }}
          <input
            v-model="agentName"
            type="text"
            :placeholder="$t('AGENT_MGMT.EDIT.FORM.NAME.PLACEHOLDER')"
            @input="v$.agentName.$touch"
          />
        </label>
      </div>

      <div class="w-full">
        <label :class="{ error: v$.selectedRoleId.$error }">
          {{ $t('AGENT_MGMT.EDIT.FORM.AGENT_TYPE.LABEL') }}
          <select v-model="selectedRoleId" @change="v$.selectedRoleId.$touch">
            <option v-for="role in roles" :key="role.id" :value="role.id">
              {{ role.label }}
            </option>
          </select>
          <span v-if="v$.selectedRoleId.$error" class="message">
            {{ $t('AGENT_MGMT.EDIT.FORM.AGENT_TYPE.ERROR') }}
          </span>
        </label>
      </div>

      <div v-if="showsJobTitle" class="w-full">
        <label>
          {{ $t('AGENT_MGMT.EDIT.FORM.JOB_TITLE.LABEL') }}
          <input
            v-model="jobTitle"
            type="text"
            maxlength="40"
            :placeholder="$t('AGENT_MGMT.EDIT.FORM.JOB_TITLE.PLACEHOLDER')"
          />
        </label>
      </div>

      <AgentAccessProfileField
        v-model="accessProfileId"
        :role="selectedRole?.name"
        :disabled="id === currentUserId"
      />

      <div class="w-full">
        <label :class="{ error: v$.agentAvailability.$error }">
          {{ $t('PROFILE_SETTINGS.FORM.AVAILABILITY.LABEL') }}
          <select
            v-model="agentAvailability"
            @change="v$.agentAvailability.$touch"
          >
            <option
              v-for="status in availabilityStatuses"
              :key="status.value"
              :value="status.value"
            >
              {{ status.label }}
            </option>
          </select>
          <span v-if="v$.agentAvailability.$error" class="message">
            {{ $t('AGENT_MGMT.EDIT.FORM.AGENT_AVAILABILITY.ERROR') }}
          </span>
        </label>
      </div>

      <AgentPasswordFields
        v-if="provider !== 'saml'"
        v-model:password="password"
        v-model:password-confirmation="passwordConfirmation"
      />

      <AgentMembershipsFields
        v-model:inbox-ids="inboxIds"
        v-model:team-ids="teamIds"
      />

      <div class="flex flex-row justify-start w-full gap-2 px-0 py-2">
        <div class="w-[50%] ltr:text-left rtl:text-right">
          <Button
            v-if="provider !== 'saml'"
            ghost
            type="button"
            icon="i-lucide-lock-keyhole"
            class="!px-2"
            :label="$t('AGENT_MGMT.EDIT.PASSWORD_RESET.ADMIN_RESET_BUTTON')"
            @click.prevent="resetPassword"
          />
        </div>
        <div class="w-[50%] flex justify-end items-center gap-2">
          <Button
            faded
            slate
            type="reset"
            :label="$t('AGENT_MGMT.EDIT.CANCEL_BUTTON_TEXT')"
            @click.prevent="emit('close')"
          />
          <Button
            type="submit"
            :label="$t('AGENT_MGMT.EDIT.FORM.SUBMIT')"
            :disabled="v$.$invalid || uiFlags.isUpdating"
            :is-loading="uiFlags.isUpdating"
          />
        </div>
      </div>
    </form>
  </div>
</template>
