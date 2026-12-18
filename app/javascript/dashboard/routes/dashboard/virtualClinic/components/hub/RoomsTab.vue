<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEmitter } from 'dashboard/composables/emitter';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import AgentsAPI from 'dashboard/api/agents';
import Button from 'dashboard/components-next/button/Button.vue';
import LockedButton from './LockedButton.vue';

// Rooms (T16, Padrão): channels with people and AI teammates. A teammate
// answers only when mentioned (@Helena); a message with no mention stays
// between the people. Each person sees only the rooms they are in.
const props = defineProps({
  aiTeam: { type: Object, required: true },
  locks: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const { formatMessage } = useMessageFormatter();
const rooms = ref([]);
const open = ref(null);
const messages = ref([]);
const draft = ref('');
const creating = ref(false);
const form = ref({ name: '', user_ids: [], agent_keys: [] });
const people = ref([]);

const locked = computed(() => props.locks.rooms === true);
const canManage = computed(() => props.aiTeam.manages_team === true);
const teammates = computed(() => props.aiTeam.members || []);
const nameOf = key =>
  teammates.value.find(member => member.persona === key)?.name || key;
const speaker = message =>
  message.role === 'user' ? message.author : nameOf(message.persona);

const load = async () => {
  if (locked.value) return;
  const { data } = await VirtualClinicAPI.getRooms();
  rooms.value = data.rooms;
};

const enter = async room => {
  const { data } = await VirtualClinicAPI.getRoom(room.id);
  open.value = data;
  messages.value = data.messages;
};

const send = async () => {
  const content = draft.value.trim();
  if (!content) return;
  draft.value = '';
  await VirtualClinicAPI.postRoomMessage(open.value.id, content);
};

const startCreate = async () => {
  creating.value = true;
  const { data } = await AgentsAPI.get();
  people.value = data;
};

const create = async () => {
  await VirtualClinicAPI.createRoom(form.value);
  creating.value = false;
  form.value = { name: '', user_ids: [], agent_keys: [] };
  await load();
};

const remove = async room => {
  await VirtualClinicAPI.deleteRoom(room.id);
  open.value = null;
  await load();
};

useEmitter('virtualClinicRoomMessage', data => {
  if (!open.value || data.room_id !== open.value.id) return;
  const shown = messages.value.find(message => message.id === data.id);
  if (shown) Object.assign(shown, data);
  else messages.value.push(data);
});

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div class="flex items-start justify-between gap-3">
      <p class="text-sm text-n-slate-11">{{ t('VIRTUAL_CLINIC.ROOMS.ABOUT') }}</p>
      <LockedButton
        v-if="locked || canManage"
        feature="rooms"
        :locked="locked"
        icon="i-lucide-plus"
        :label="t('VIRTUAL_CLINIC.ROOMS.NEW')"
        data-new-room
        @click="startCreate"
      />
    </div>

    <div
      v-if="creating"
      class="flex flex-col gap-2 p-3 border rounded-xl border-n-weak"
      data-room-form
    >
      <input
        v-model="form.name"
        class="px-2 py-1 text-sm border rounded-lg border-n-weak bg-n-solid-1 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.ROOMS.NAME')"
        data-room-name
      />
      <p class="text-xs font-medium text-n-slate-11">{{ t('VIRTUAL_CLINIC.ROOMS.PEOPLE') }}</p>
      <label
        v-for="person in people"
        :key="person.id"
        class="flex items-center gap-2 text-sm text-n-slate-12"
      >
        <input v-model="form.user_ids" type="checkbox" :value="person.id" />
        {{ person.name }}
      </label>
      <p class="text-xs font-medium text-n-slate-11">{{ t('VIRTUAL_CLINIC.ROOMS.AGENTS') }}</p>
      <label
        v-for="member in teammates"
        :key="member.persona"
        class="flex items-center gap-2 text-sm text-n-slate-12"
      >
        <input v-model="form.agent_keys" type="checkbox" :value="member.persona" />
        {{ member.name }}
      </label>
      <div class="flex gap-2">
        <Button
          size="sm"
          :label="t('VIRTUAL_CLINIC.ROOMS.CREATE')"
          :disabled="!form.name.trim()"
          data-create-room
          @click="create"
        />
        <Button
          size="sm"
          variant="faded"
          :label="t('VIRTUAL_CLINIC.ROOMS.CANCEL')"
          @click="creating = false"
        />
      </div>
    </div>

    <div v-if="open" class="flex flex-col gap-2" data-room>
      <div class="flex items-center justify-between gap-2">
        <button type="button" class="text-xs underline text-n-slate-11" @click="open = null">
          {{ t('VIRTUAL_CLINIC.ROOMS.BACK') }}
        </button>
        <p class="text-sm font-medium text-n-slate-12">{{ open.name }}</p>
        <Button
          v-if="canManage"
          icon="i-lucide-trash-2"
          variant="ghost"
          size="xs"
          :title="t('VIRTUAL_CLINIC.ROOMS.DELETE')"
          @click="remove(open)"
        />
      </div>
      <p class="text-xs text-n-slate-10">
        {{ t('VIRTUAL_CLINIC.ROOMS.HOW_TO_MENTION', { names: open.agents.map(nameOf).join(', ') }) }}
      </p>
      <ul class="flex flex-col gap-2 max-h-96 overflow-y-auto">
        <li
          v-for="message in messages"
          :key="message.id"
          class="px-3 py-2 text-sm rounded-xl"
          :class="message.role === 'user' ? 'bg-n-alpha-1' : 'bg-n-blue-2'"
          data-room-message
        >
          <p class="text-xs font-medium text-n-slate-11">{{ speaker(message) }}</p>
          <p v-if="message.status === 'pending'" class="text-n-slate-10">
            {{ t('VIRTUAL_CLINIC.CHAT.THINKING', { name: speaker(message) }) }}
          </p>
          <div
            v-else
            v-dompurify-html="formatMessage(message.content || '', false, false)"
            class="leading-relaxed text-n-slate-12"
          />
        </li>
      </ul>
      <div class="flex items-end gap-2">
        <textarea
          v-model="draft"
          rows="2"
          class="flex-1 px-3 py-2 text-sm border rounded-xl resize-none border-n-weak bg-n-solid-2 text-n-slate-12"
          :placeholder="t('VIRTUAL_CLINIC.ROOMS.PLACEHOLDER')"
          data-room-draft
        />
        <Button
          icon="i-lucide-send-horizontal"
          :disabled="!draft.trim()"
          data-room-send
          @click="send"
        />
      </div>
    </div>

    <template v-else>
      <p v-if="!rooms.length" class="text-sm text-n-slate-10" data-empty>
        {{ t('VIRTUAL_CLINIC.ROOMS.EMPTY') }}
      </p>
      <button
        v-for="room in rooms"
        :key="room.id"
        type="button"
        class="flex flex-col items-start gap-0.5 p-3 text-left border rounded-xl border-n-weak hover:bg-n-alpha-1"
        data-room-item
        @click="enter(room)"
      >
        <span class="text-sm font-medium text-n-slate-12">{{ room.name }}</span>
        <span class="text-xs text-n-slate-10">
          {{ [...room.people.map(person => person.name), ...room.agents.map(nameOf)].join(', ') }}
        </span>
      </button>
    </template>
  </div>
</template>
