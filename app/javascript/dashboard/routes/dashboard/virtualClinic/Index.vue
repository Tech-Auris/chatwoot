<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useEmitter } from 'dashboard/composables/emitter';
import VirtualClinicShell from './components/VirtualClinicShell.vue';
import TeamPanel from './components/TeamPanel.vue';
import ClinicMap from './components/ClinicMap.vue';
import EditorPanel from './components/EditorPanel.vue';
import AvatarEditor from './components/AvatarEditor.vue';
import NewsPanel from './components/NewsPanel.vue';
import ProfileEditor from './components/ProfileEditor.vue';
import MemberSettings from './components/MemberSettings.vue';
import AiTeamSettings from './components/AiTeamSettings.vue';
import AgentsHub from './components/hub/AgentsHub.vue';
import { useHelenaNews } from './composables/useHelenaNews';
import { FLOORS, defaultLook, withGuests } from './engine/layout';
import { SUGGESTED } from './engine/seasons';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useClinicLayout } from './composables/useClinicLayout';
import { useVirtualClinicConfig } from './composables/useVirtualClinicConfig';
import { useVirtualClinicStatus } from './composables/useVirtualClinicStatus';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { currentAccount } = useAccount();
const { configs, load } = useVirtualClinicConfig();
const selectedMember = ref('');
// A question picked in a teammate's ⓘ, left in the chat field when it opens.
const pickedQuestion = ref('');
const map = ref(null);
// The clinic as the account arranged it, and the editor.
const editor = reactive(useClinicLayout());
const peopleOnMap = ref([]);
// Open alerts per AI teammate (the "❗"), kept live by the cable.
const alertCounts = useMapGetter('virtualClinic/getAlertCounts');
// The manager asking the secretary something (delegation), for the map.
const consulting = ref(null);
useEmitter('virtualClinicActivity', data => {
  consulting.value =
    data.state === 'asking'
      ? { persona: data.persona, target: data.target }
      : null;
});
const currentUser = useMapGetter('getCurrentUser');
const { uiSettings, updateUISettings } = useUISettings();

// The avatar of whoever opened the clinic.
const me = computed(() =>
  currentUser.value?.id
    ? {
        id: currentUser.value.id,
        name:
          currentUser.value.available_name ||
          currentUser.value.display_name ||
          currentUser.value.name,
        accountId: Number(route.params.accountId),
        pubsubToken: currentUser.value.pubsub_token,
        avatar: uiSettings.value.virtual_clinic_avatar || null,
      }
    : null
);

const clinicName = computed(() => currentAccount.value?.name || '');
const aiTeam = computed(() => configs.value[route.params.accountId] || null);
// The clinic plus a seat for each agent the clinic created (not while editing:
// the editor moves only Clara, Helena and Luciano).
const mapLayout = computed(() =>
  editor.editing
    ? editor.layout
    : withGuests(editor.layout, aiTeam.value?.members || [])
);
const editorMembers = computed(() =>
  (aiTeam.value?.members || []).filter(member => member.origin !== 'clinic')
);
const { status } = useVirtualClinicStatus(
  computed(() => aiTeam.value?.visible === true)
);
// The avatar editor, for the user's own look (`{ persona: null }`) or for
// an AI teammate's (from the team panel, or while editing the clinic).
const avatarFor = ref(null);
const editingProfile = ref(false);
// The gear next to an AI teammate: their name (and the manager's summaries).
const settingsFor = ref('');
// "Equipe de IA": which teammates the clinic uses.
const teamSettingsOpen = ref(false);
// Auris Agents: skills, memory, routines (administrators and managers).
const hubOpen = ref(false);
// The tab the hub opens on: the Equipe screen links here with `?hub=`.
const hubTab = ref('agents');
const settingsName = computed(
  () =>
    aiTeam.value?.members.find(m => m.persona === settingsFor.value)?.name || ''
);
// The look picked from "Editar perfil": saved with the profile, not before.
const profileAvatar = ref(null);
const openProfile = () => {
  profileAvatar.value = null;
  editingProfile.value = true;
};
const avatarEditor = computed(() => {
  if (!avatarFor.value) return null;
  const floor = editor.layout.floors[0].block;
  const { persona } = avatarFor.value;
  if (avatarFor.value.required) {
    return {
      seasons: aiTeam.value?.seasons,
      title: t('VIRTUAL_CLINIC.AVATAR.TITLE_FIRST'),
      name: me.value?.name,
      avatar: {},
      floor,
      required: true,
    };
  }
  if (!persona) {
    const current = avatarFor.value.fromProfile && profileAvatar.value;
    return {
      seasons: aiTeam.value?.seasons,
      title: t('VIRTUAL_CLINIC.AVATAR.TITLE'),
      name: me.value?.name,
      avatar: current || me.value?.avatar || defaultLook(me.value?.id),
      floor,
    };
  }
  const member = aiTeam.value?.members.find(m => m.persona === persona);
  const spot = editor.layout.team[persona];
  const name = spot.name || member?.name || '';
  return {
    seasons: aiTeam.value?.seasons,
    title: t('VIRTUAL_CLINIC.AVATAR.TITLE_TEAM', { name }),
    name,
    avatar: spot.avatar || { sheet: spot.sheet },
    floor,
  };
});
// Everyone makes their avatar on their first visit: the editor opens and
// can't be closed, and the map waits for the look.
const needsAvatar = computed(() => !!me.value && !me.value.avatar);
watch(
  needsAvatar,
  needed => {
    if (needed) avatarFor.value = { persona: null, required: true };
  },
  { immediate: true }
);

// A teammate in a premade character keeps it as `sheet`.
const teamLook = look =>
  look.sheet ? { sheet: look.sheet, avatar: undefined } : { avatar: look };
const saveAvatar = look => {
  const { persona, fromProfile } = avatarFor.value;
  if (fromProfile) profileAvatar.value = look;
  else if (!persona) updateUISettings({ virtual_clinic_avatar: look });
  else if (editor.editing) editor.setTeam(persona, teamLook(look));
  else editor.saveTeam(persona, teamLook(look));
};

// Clicking an AI teammate opens the talk in the internal chat, in full
// screen, like clicking a person.
const chatMember = computed(() => {
  if (editor.editing) return null;
  return (
    aiTeam.value?.members.find(
      m => m.persona === selectedMember.value && m.chat_enabled
    ) || null
  );
});
watch(chatMember, member => {
  if (!member) return;
  // Replaced when it came from a `?member=` link, so "back" skips the map.
  router[route.query.member ? 'replace' : 'push']({
    name: 'internal_chat_ai',
    params: { accountId: route.params.accountId, persona: member.persona },
    query: pickedQuestion.value ? { question: pickedQuestion.value } : {},
  });
  // Handed over once, so opening the chat later starts with an empty field.
  pickedQuestion.value = '';
});

// The manager's news for this person: notifications since they last opened
// her and a new version. Her "!" counts them; opening her shows them once.
const NEWS_PERSONA = 'manager';
const news = useHelenaNews(computed(() => currentUser.value?.id));
const shownNews = ref(null);
const teamAlerts = computed(() => {
  const counts = alertCounts.value || {};
  return {
    ...counts,
    [NEWS_PERSONA]: (counts[NEWS_PERSONA] || 0) + news.count.value,
  };
});
// Without the chat, the manager tells her news here (with the chat, in it).
watch(selectedMember, persona => {
  if (persona !== NEWS_PERSONA || chatMember.value) return;
  shownNews.value = {
    notifications: [...news.notifications.value],
    release: news.release.value,
  };
  news.markSeen();
});
const newsMember = computed(() => {
  if (chatMember.value || editor.editing) return null;
  if (selectedMember.value !== NEWS_PERSONA) return null;
  return aiTeam.value?.members.find(m => m.persona === NEWS_PERSONA) || null;
});

const askMember = ({ persona, question }) => {
  selectedMember.value = persona;
  pickedQuestion.value = question;
};

const closeChat = () => {
  selectedMember.value = '';
  if (route.query.member) router.replace({ query: {} });
};

watch(
  () => route.query.hub,
  tab => {
    if (!tab) return;
    hubTab.value = String(tab);
    hubOpen.value = true;
    router.replace({ query: {} });
  },
  { immediate: true }
);

// Old links (and the chat list, without the chat) send `?member=`.
watch(
  () => route.query.member,
  member => {
    if (member) selectedMember.value = member;
  },
  { immediate: true }
);

const startEditing = () => {
  closeChat();
  editor.start();
};

// Saved by someone (maybe in another tab): draw it again, with the names.
const reloadLayout = () => {
  editor.load();
  load(route.params.accountId);
};

const saveLayout = async () => {
  const saved = await editor.save(
    map.value.check(editor.layout),
    t('VIRTUAL_CLINIC.EDITOR.ERRORS.SAVE')
  );
  if (saved) load(route.params.accountId);
};

// A new piece goes in the middle of the room it belongs to.
const ROOM_OF_FOLDER = {
  '1_recepcao': 0,
  '2_sala_de_espera': 1,
  '3_gerencia': 2,
  '4_copa': 3,
};
// Decoration packs go in the recepção.
const addItem = sprite => {
  const room = FLOORS[ROOM_OF_FOLDER[sprite.split('/')[0]] ?? 0];
  editor.addItem(sprite, room.x + room.w / 2 - 16, room.y + room.h / 2 - 16);
};

onMounted(() => {
  load(route.params.accountId);
  editor.load();
  store.dispatch('agents/get');
});
</script>

<template>
  <VirtualClinicShell>
    <EditorPanel
      v-if="editor.editing"
      :editor="editor"
      :members="editorMembers"
      :seasons="aiTeam?.seasons"
      @save="saveLayout"
      @add-item="addItem"
      @decorate="editor.addItems(SUGGESTED[$event] || [])"
      @edit-avatar="avatarFor = { persona: $event }"
    />
    <TeamPanel
      v-else
      :clinic-name="clinicName"
      :ai-team="aiTeam"
      :status="status"
      :selected="selectedMember"
      :people-on-map="peopleOnMap"
      :alert-counts="teamAlerts"
      @select-member="selectedMember = $event"
      @edit="startEditing"
      @edit-avatar="avatarFor = { persona: $event || null }"
      @edit-profile="openProfile"
      @member-settings="settingsFor = $event"
      @team-settings="teamSettingsOpen = true"
      @open-hub="hubOpen = true"
      @ask="askMember"
    />
    <ClinicMap
      v-if="!needsAvatar"
      ref="map"
      :ai-team="aiTeam"
      :status="status"
      :me="me"
      :layout="mapLayout"
      :editor="editor"
      :consulting="consulting"
      :alert-counts="teamAlerts"
      @select-member="selectedMember = $event"
      @people-on-map="peopleOnMap = $event"
      @layout-changed="reloadLayout"
    />
    <NewsPanel
      v-if="newsMember && shownNews"
      :member="newsMember"
      :news="shownNews"
      @close="closeChat"
    />
    <MemberSettings
      v-if="settingsFor"
      :persona="settingsFor"
      :name="settingsName"
      :editor="editor"
      @renamed="load(route.params.accountId)"
      @close="settingsFor = ''"
    />
    <AiTeamSettings
      v-if="teamSettingsOpen"
      :roster="aiTeam?.roster || []"
      :editor="editor"
      @saved="load(route.params.accountId)"
      @close="teamSettingsOpen = false"
    />
    <AgentsHub
      v-if="hubOpen && aiTeam"
      :ai-team="aiTeam"
      :initial-tab="hubTab"
      @changed="load(route.params.accountId)"
      @close="
        hubOpen = false;
        hubTab = 'agents';
      "
    />
    <ProfileEditor
      v-if="editingProfile"
      :avatar="profileAvatar || me?.avatar"
      :new-avatar="profileAvatar"
      @edit-avatar="avatarFor = { persona: null, fromProfile: true }"
      @close="editingProfile = false"
    />
    <AvatarEditor
      v-if="avatarEditor"
      v-bind="avatarEditor"
      @save="saveAvatar"
      @close="avatarFor = null"
    />
  </VirtualClinicShell>
</template>
