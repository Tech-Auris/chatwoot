<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import { emitter } from 'shared/helpers/mitt';
import CreateChannelModal from 'dashboard/routes/dashboard/internalChat/CreateChannelModal.vue';
import CreateDMModal from 'dashboard/routes/dashboard/internalChat/CreateDMModal.vue';
import PlanLock from '../hub/PlanLock.vue';
import AgentsHub from '../hub/AgentsHub.vue';
import AgentAvatar from './AgentAvatar.vue';
import { useVirtualClinicConfig } from '../../composables/useVirtualClinicConfig';
import { teamItems, splitByUnread, matchesSearch, timeLabel } from './teamList';
import { workingAgents } from '../../activityStore';

// The left column of the Auris Agents "Equipe" screen (the internal chat of
// accounts with Auris Agents): people, AI teammates and channels in one list,
// most recent first, each with photo, name, job, last message, time and
// unread count. "Todos / Não lidas" on top, with the search.
const { t } = useI18n();
const store = useStore();
const route = useRoute();
const router = useRouter();
const { uiSettings, updateUISettings } = useUISettings();
const { configs, load } = useVirtualClinicConfig();

const accountId = computed(() => route.params.accountId);
const aiTeam = computed(() => configs.value[accountId.value] || null);
const people = useMapGetter('agents/getNonInternalAgents');
const currentUserId = useMapGetter('getCurrentUserID');
const channels = computed(() => store.getters['internalChat/getChannels']);
const alertCounts = useMapGetter('virtualClinic/getAlertCounts');
const draftCount = computed(
  () => (store.getters['internalChat/drafts/getDrafts'] || []).length
);
const isAdmin = computed(
  () => store.getters.getCurrentRole === 'administrator'
);

const search = ref('');
const tab = computed(() => uiSettings.value?.auris_agents_list_tab || 'all');
const menuOpen = ref(false);
const inviting = ref(false);
const creatingAgent = ref(false);
const createChannelModal = ref(null);
const createDMModal = ref(null);

const items = computed(() =>
  teamItems({
    members: aiTeam.value?.members || [],
    people: people.value || [],
    channels: channels.value || [],
    currentUserId: currentUserId.value,
    alertCounts: alertCounts.value || {},
    route,
  }).filter(item => matchesSearch(item, search.value))
);
const groups = computed(() => splitByUnread(items.value));
// Agents working right now show "trabalhando…" instead of the last message.
const working = computed(() => workingAgents());
const isWorking = item =>
  item.kind === 'agent' && working.value.has(item.member.persona);
const unreadTotal = computed(() => groups.value.unread.length);
const sections = computed(() =>
  tab.value === 'unread'
    ? [{ key: 'UNREAD', items: groups.value.unread }]
    : [
        { key: 'UNREAD', items: groups.value.unread },
        { key: 'ALL', items: groups.value.rest },
      ]
);

const viewTabs = computed(() => [
  { key: 'team', label: t('VIRTUAL_CLINIC.RAIL.CHAT') },
  { key: 'map', label: t('VIRTUAL_CLINIC.RAIL.MAP') },
]);
const listTabs = computed(() => [
  { key: 'all', label: t('VIRTUAL_CLINIC.TEAM.TABS.ALL') },
  {
    key: 'unread',
    label: t('VIRTUAL_CLINIC.TEAM.TABS.UNREAD'),
    count: unreadTotal.value,
  },
]);
const goToMap = selected => {
  if (selected.key === 'map') {
    router.push({
      name: 'virtual_clinic_index',
      params: { accountId: accountId.value },
    });
  }
};
const pickTab = selected =>
  updateUISettings({ auris_agents_list_tab: selected.key });

// The chat opens beside the list even when it is off: there it says why.
const openAgent = member =>
  router.push({
    name: 'internal_chat_ai',
    params: { accountId: accountId.value, persona: member.persona },
  });

const openChannel = channel =>
  router.push({
    name:
      channel.channel_type === 'dm'
        ? 'internal_chat_dm'
        : 'internal_chat_channel',
    params: { accountId: accountId.value, channelId: channel.id },
  });

// A person without a conversation yet: the direct message is created now.
const openPerson = async item => {
  if (item.channel) {
    openChannel(item.channel);
    return;
  }
  const channel = await store.dispatch('internalChat/create', {
    channel: { channel_type: 'dm' },
    member_ids: [item.person.id],
  });
  openChannel(channel);
};

const open = item => {
  if (item.kind === 'agent') openAgent(item.member);
  else if (item.kind === 'person') openPerson(item);
  else openChannel(item.channel);
};

const newAgent = () => {
  menuOpen.value = false;
  if (aiTeam.value?.locks?.clinic_agents) {
    inviting.value = true;
    return;
  }
  creatingAgent.value = true;
};
const newDM = () => {
  menuOpen.value = false;
  createDMModal.value?.open();
};
const newChannel = () => {
  menuOpen.value = false;
  createChannelModal.value?.open();
};
const openDrafts = () =>
  router.push({
    name: 'internal_chat_drafts',
    params: { accountId: accountId.value },
  });

// An answer of a teammate is ready: the list shows it (and, when that chat
// is open, it is read already).
let reloadTimer = null;
const onAnswer = async data => {
  if (data?.status !== 'done') return;
  if (
    route.name === 'internal_chat_ai' &&
    route.params.persona === data.persona
  ) {
    await VirtualClinicAPI.readThread(data.persona).catch(() => {});
  }
  clearTimeout(reloadTimer);
  reloadTimer = setTimeout(() => load(accountId.value), 500);
};

// Opening a teammate's chat reads it (the API marks it on open).
watch(
  () => route.params.persona,
  persona => {
    const member = aiTeam.value?.members.find(m => m.persona === persona);
    if (member) member.unread_count = 0;
  }
);

onMounted(() => {
  load(accountId.value);
  emitter.on('virtualClinicMessageUpdated', onAnswer);
  emitter.on('virtualClinicMessageCreated', onAnswer);
});
onBeforeUnmount(() => {
  clearTimeout(reloadTimer);
  emitter.off('virtualClinicMessageUpdated', onAnswer);
  emitter.off('virtualClinicMessageCreated', onAnswer);
});
</script>

<template>
  <div
    class="flex flex-col h-full border-r w-80 shrink-0 border-n-weak bg-n-solid-2"
    data-test="team-sidebar"
  >
    <div class="flex flex-col gap-3 px-3 pt-3 pb-2">
      <h1 class="sr-only">{{ t('INTERNAL_CHAT.TEAM_TITLE') }}</h1>
      <TabBar :tabs="viewTabs" :initial-active-tab="0" @tab-changed="goToMap" />
      <div class="flex items-center gap-2">
        <label
          class="flex items-center flex-1 h-8 gap-2 px-2 rounded-lg bg-n-alpha-1 text-n-slate-10"
        >
          <Icon icon="i-lucide-search" class="size-4 shrink-0" />
          <input
            v-model="search"
            type="search"
            :placeholder="t('VIRTUAL_CLINIC.TEAM.SEARCH')"
            :aria-label="t('VIRTUAL_CLINIC.TEAM.SEARCH')"
            class="reset-base flex-1 min-w-0 text-sm bg-transparent outline-none text-n-slate-12 placeholder-n-slate-10"
            data-test="team-search"
          />
        </label>
        <div class="relative">
          <Button
            icon="i-lucide-plus"
            variant="outline"
            color="slate"
            size="sm"
            :title="t('VIRTUAL_CLINIC.TEAM.NEW.TITLE')"
            @click="menuOpen = !menuOpen"
          />
          <div
            v-if="menuOpen"
            class="absolute right-0 z-20 flex flex-col p-1 mt-1 border rounded-lg shadow-lg w-48 top-full border-n-weak bg-n-solid-3"
          >
            <button
              type="button"
              class="flex items-center gap-2 px-2 py-1.5 text-sm text-left rounded-md text-n-slate-12 hover:bg-n-alpha-2"
              @click="newDM"
            >
              <Icon icon="i-lucide-message-circle" class="size-4" />
              {{ t('VIRTUAL_CLINIC.TEAM.NEW.DM') }}
            </button>
            <button
              v-if="isAdmin"
              type="button"
              class="flex items-center gap-2 px-2 py-1.5 text-sm text-left rounded-md text-n-slate-12 hover:bg-n-alpha-2"
              @click="newChannel"
            >
              <Icon icon="i-lucide-hash" class="size-4" />
              {{ t('VIRTUAL_CLINIC.TEAM.NEW.CHANNEL') }}
            </button>
            <button
              v-if="aiTeam?.manages_team"
              type="button"
              class="flex items-center gap-2 px-2 py-1.5 text-sm text-left rounded-md text-n-slate-12 hover:bg-n-alpha-2"
              :data-locked="!!aiTeam?.locks?.clinic_agents"
              data-test="new-agent"
              @click="newAgent"
            >
              <Icon
                :icon="
                  aiTeam?.locks?.clinic_agents
                    ? 'i-lucide-lock'
                    : 'i-lucide-sparkles'
                "
                class="size-4"
              />
              {{ t('VIRTUAL_CLINIC.TEAM.NEW.AGENT') }}
            </button>
          </div>
        </div>
      </div>
      <TabBar
        :tabs="listTabs"
        :initial-active-tab="tab === 'unread' ? 1 : 0"
        @tab-changed="pickTab"
      />
    </div>

    <div class="flex-1 px-2 pb-2 overflow-y-auto">
      <button
        v-if="draftCount"
        type="button"
        class="flex items-center w-full gap-2 px-2 py-1.5 mb-1 text-sm rounded-lg text-n-slate-11 hover:bg-n-alpha-1"
        @click="openDrafts"
      >
        <Icon icon="i-lucide-file-edit" class="size-4" />
        <span class="flex-1 text-left">{{
          t('INTERNAL_CHAT.DRAFT.TITLE')
        }}</span>
        <span class="text-xs text-n-slate-10">{{ draftCount }}</span>
      </button>

      <section
        v-for="section in sections"
        v-show="section.items.length"
        :key="section.key"
        class="mb-2"
      >
        <h3 class="px-2 pt-2 pb-1 text-xs font-medium text-n-slate-10">
          {{
            t(`VIRTUAL_CLINIC.TEAM.SECTIONS.${section.key}`, {
              count: section.items.length,
            })
          }}
        </h3>
        <button
          v-for="item in section.items"
          :key="item.id"
          type="button"
          class="flex items-start w-full gap-3 px-2 py-2 text-left rounded-xl"
          :class="item.active ? 'bg-n-alpha-2' : 'hover:bg-n-alpha-1'"
          :data-test="`team-item-${item.id}`"
          @click="open(item)"
        >
          <span class="relative shrink-0">
            <AgentAvatar
              v-if="item.kind === 'agent'"
              :member="item.member"
              :size="40"
            />
            <Avatar
              v-else-if="item.kind === 'person'"
              :name="item.name"
              :src="item.person.thumbnail || ''"
              :status="item.person.availability_status"
              :size="40"
              rounded-full
              hide-offline-status
            />
            <span
              v-else
              class="grid rounded-xl size-10 place-items-center bg-n-alpha-2 text-n-slate-11"
            >
              <Icon
                :icon="item.private ? 'i-lucide-lock' : 'i-lucide-hash'"
                class="size-5"
              />
            </span>
            <span
              v-if="item.unread"
              class="absolute -bottom-1 -left-1 grid min-w-5 h-5 px-1 rounded-full place-items-center bg-n-brand text-xs font-semibold text-white"
            >
              {{ item.unread }}
            </span>
          </span>
          <span class="flex flex-col flex-1 min-w-0 gap-0.5">
            <span class="flex items-center gap-1.5 min-w-0">
              <span
                class="text-sm truncate text-n-slate-12"
                :class="item.unread ? 'font-semibold' : 'font-medium'"
              >
                {{ item.name }}
              </span>
              <Icon
                v-if="item.favorited"
                icon="i-lucide-star"
                class="size-3 shrink-0 text-n-amber-9"
              />
              <span
                v-if="item.title"
                class="px-1.5 py-px text-xs rounded-md truncate max-w-28 bg-n-alpha-2 text-n-slate-11"
              >
                {{ item.title }}
              </span>
              <span
                v-if="item.kind === 'agent'"
                class="px-1.5 py-px text-xs font-medium rounded-md shrink-0 bg-n-brand/10 text-n-brand"
              >
                {{ t('VIRTUAL_CLINIC.TEAM.AI') }}
              </span>
              <span
                v-if="item.lastAt"
                class="ml-auto text-xs shrink-0 text-n-slate-10"
              >
                {{ timeLabel(item.lastAt, t) }}
              </span>
            </span>
            <span
              v-if="isWorking(item)"
              class="text-xs italic truncate text-n-brand"
              data-test="working"
            >
              {{ t('AURIS_AGENTS.ACTIVITY.WORKING_NOW') }}
            </span>
            <span
              v-else
              class="text-xs truncate"
              :class="item.unread ? 'text-n-slate-12' : 'text-n-slate-11'"
            >
              {{ item.preview || t('VIRTUAL_CLINIC.TEAM.NO_MESSAGES') }}
            </span>
          </span>
        </button>
      </section>

      <p
        v-if="!items.length"
        class="px-4 py-8 text-sm text-center text-n-slate-10"
      >
        {{
          tab === 'unread'
            ? t('VIRTUAL_CLINIC.TEAM.EMPTY_UNREAD')
            : t('VIRTUAL_CLINIC.TEAM.EMPTY')
        }}
      </p>
    </div>

    <CreateChannelModal ref="createChannelModal" />
    <CreateDMModal ref="createDMModal" />
    <PlanLock
      v-if="inviting"
      feature="clinic_agents"
      @close="inviting = false"
    />
    <AgentsHub
      v-if="creatingAgent && aiTeam"
      :ai-team="aiTeam"
      initial-tab="agents"
      @changed="load(accountId)"
      @close="creatingAgent = false"
    />
  </div>
</template>
