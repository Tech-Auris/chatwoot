<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import Button from 'dashboard/components-next/button/Button.vue';
import PeopleList from './PeopleList.vue';
import PersonaInfo from './PersonaInfo.vue';
import { canChat, faceLines, formatReais, isFaded } from '../teamStatus';

const props = defineProps({
  clinicName: { type: String, default: '' },
  aiTeam: { type: Object, default: null },
  status: { type: Object, default: null },
  selected: { type: String, default: '' },
  // User ids walking on the map right now.
  peopleOnMap: { type: Array, default: () => [] },
  // Open alerts per AI teammate (❗).
  alertCounts: { type: Object, default: () => ({}) },
});

const emit = defineEmits([
  'selectMember',
  'edit',
  'editAvatar',
  'editProfile',
  'memberSettings',
  'teamSettings',
  'openHub',
  'ask',
]);
const { t } = useI18n();
const route = useRoute();
const members = computed(() => props.aiTeam?.members || []);
const chatWith = persona => canChat(persona, props.aiTeam);

// Where the administrator goes to be able to talk to the AI team.
const missingAction = computed(() => {
  if (props.aiTeam?.chat_missing === 'mcp') {
    return {
      label: t('VIRTUAL_CLINIC.AI_TEAM.ENABLE_MCP'),
      hint: t('VIRTUAL_CLINIC.AI_TEAM.MISSING_MCP'),
      to: { name: 'settings_integrations_mcp' },
    };
  }
  if (props.aiTeam?.chat_missing === 'openai_key') {
    return {
      label: t('VIRTUAL_CLINIC.AI_TEAM.CONFIGURE_OPENAI'),
      hint: t('VIRTUAL_CLINIC.AI_TEAM.MISSING_OPENAI'),
      to: {
        name: 'settings_applications_integration',
        params: { integration_id: 'openai' },
      },
    };
  }
  return null;
});

// The month numbers of the manager and the marketing teammate, from the live
// status (agents don't get the manager's). What Clara does is in her
// attendance line.
const monthLine = persona => {
  if (persona === 'marketing' && props.status?.marketing) {
    const { active_campaigns: campaigns, cost_per_appointment: cost } =
      props.status.marketing;
    return cost === null
      ? t('VIRTUAL_CLINIC.STATUS.MARKETING_CAMPAIGNS', { campaigns })
      : t('VIRTUAL_CLINIC.STATUS.MARKETING', {
          campaigns,
          cost: formatReais(cost),
        });
  }
  if (persona !== 'manager' || !props.status?.manager) return '';
  const { leads, conversion_rate: rate } = props.status.manager.month;
  return rate === null
    ? t('VIRTUAL_CLINIC.STATUS.MANAGER_LEADS', { leads })
    : t('VIRTUAL_CLINIC.STATUS.MANAGER', { leads, rate });
};

// The manager also opens without the chat: she has the person's news.
const select = member => {
  if (chatWith(member.persona) || member.persona === 'manager') {
    emit('selectMember', member.persona);
  }
};
</script>

<template>
  <section
    class="flex flex-col w-72 shrink-0 gap-4 p-4 border-r border-n-weak bg-n-solid-1"
  >
    <div class="flex items-center gap-2">
      <h1 class="flex-1 text-lg font-semibold truncate text-n-slate-12">
        {{ clinicName }}
      </h1>
      <Button
        icon="i-lucide-user-pen"
        variant="ghost"
        color="slate"
        size="xs"
        :title="t('VIRTUAL_CLINIC.PROFILE.TITLE')"
        @click="emit('editProfile')"
      />
      <Button
        v-if="aiTeam?.can_edit_layout"
        icon="i-lucide-pencil-ruler"
        variant="ghost"
        color="slate"
        size="xs"
        :title="t('VIRTUAL_CLINIC.EDITOR.EDIT')"
        @click="emit('edit')"
      />
    </div>

    <div v-if="aiTeam?.visible" class="flex flex-col gap-1">
      <div class="flex items-center gap-1 mb-1">
        <h2 class="flex-1 text-xs font-medium text-n-slate-11">
          {{ t('VIRTUAL_CLINIC.AI_TEAM.TITLE', { count: members.length }) }}
        </h2>
        <Button
          v-if="aiTeam.manages_team"
          icon="i-lucide-bot"
          variant="ghost"
          color="slate"
          size="xs"
          class="!w-5"
          data-open-hub
          :title="t('VIRTUAL_CLINIC.HUB.OPEN')"
          @click="emit('openHub')"
        />
        <Button
          v-if="aiTeam.roster?.length"
          icon="i-lucide-sliders-horizontal"
          variant="ghost"
          color="slate"
          size="xs"
          class="!w-5"
          :title="t('VIRTUAL_CLINIC.TEAM_SETTINGS.OPEN')"
          @click="emit('teamSettings')"
        />
      </div>
      <div v-for="member in members" :key="member.persona" class="relative">
        <button
          type="button"
          class="flex items-center w-full gap-3 p-2 text-left rounded-lg"
          :class="[
            chatWith(member.persona) || member.persona === 'manager'
              ? 'hover:bg-n-alpha-2'
              : 'cursor-default',
            isFaded(member.persona, status, aiTeam) ? 'opacity-50' : '',
            selected === member.persona ? 'bg-n-alpha-2' : '',
          ]"
          @click="select(member)"
        >
          <span
            class="grid text-sm font-semibold rounded-full size-9 place-items-center bg-n-teal-3 text-n-teal-11"
          >
            {{ member.name.charAt(0) }}
          </span>
          <span class="flex flex-col min-w-0">
            <span class="pr-16 text-sm font-medium text-n-slate-12">
              {{ member.name }}
              <span
                v-if="alertCounts[member.persona]"
                class="px-1.5 ml-1 text-xs font-semibold text-white rounded-full bg-n-ruby-9"
              >
                {{ alertCounts[member.persona] }}
              </span>
              <span class="ml-1 text-xs text-n-slate-11">
                {{
                  t(`VIRTUAL_CLINIC.PERSONAS.${member.persona.toUpperCase()}`)
                }}
              </span>
            </span>
            <span
              v-if="monthLine(member.persona)"
              class="text-xs truncate text-n-slate-11"
            >
              {{ monthLine(member.persona) }}
            </span>
            <span
              v-for="line in faceLines(member.persona, status, aiTeam, t)"
              :key="line.key"
              class="flex items-center gap-1.5 text-xs text-n-slate-11"
            >
              <span
                class="rounded-full size-1.5 shrink-0"
                :class="line.on ? 'bg-n-teal-9' : 'bg-n-slate-8'"
              />
              <span class="truncate">{{ line.text }}</span>
            </span>
          </span>
        </button>
        <span class="absolute flex top-2 right-1">
          <PersonaInfo
            :member="member"
            :team="members"
            :chat-enabled="chatWith(member.persona)"
            :chat-missing="member.chat_access ? aiTeam.chat_missing : null"
            @ask="emit('ask', { persona: member.persona, question: $event })"
            @chat="emit('selectMember', member.persona)"
          />
          <Button
            v-if="aiTeam.manages_team"
            icon="i-lucide-settings"
            variant="ghost"
            color="slate"
            size="xs"
            class="!w-5"
            :title="
              t('VIRTUAL_CLINIC.MEMBER_SETTINGS.OPEN', { name: member.name })
            "
            @click="emit('memberSettings', member.persona)"
          />
          <Button
            v-if="aiTeam?.can_edit_layout"
            icon="i-lucide-shirt"
            variant="ghost"
            color="slate"
            size="xs"
            class="!w-5"
            :title="t('VIRTUAL_CLINIC.AVATAR.EDIT')"
            @click="emit('editAvatar', member.persona)"
          />
        </span>
      </div>

      <div
        v-if="missingAction"
        class="flex flex-col gap-2 p-3 mt-2 rounded-lg bg-n-alpha-1"
      >
        <p class="text-xs text-n-slate-11">{{ missingAction.hint }}</p>
        <router-link :to="missingAction.to">
          <Button :label="missingAction.label" size="sm" class="w-full" />
        </router-link>
      </div>
    </div>

    <router-link
      v-if="aiTeam?.manages_team"
      :to="{
        name: 'access_profiles_list',
        params: { accountId: route.params.accountId },
        hash: '#ai_team',
      }"
      class="flex items-center gap-1.5 px-2 -mt-2 text-xs text-n-slate-11 hover:text-n-slate-12"
    >
      <span class="i-lucide-lock size-3.5" />
      {{ t('VIRTUAL_CLINIC.AI_TEAM.ACCESS_LINK') }}
    </router-link>

    <PeopleList
      :people-on-map="peopleOnMap"
      @edit-avatar="emit('editAvatar')"
      @edit-profile="emit('editProfile')"
    />
  </section>
</template>
