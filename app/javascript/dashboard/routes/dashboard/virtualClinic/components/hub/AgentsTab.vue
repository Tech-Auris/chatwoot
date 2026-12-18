<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';
import LockedButton from './LockedButton.vue';
import { GUEST_DESKS, GUEST_SHEETS } from '../../engine/layout';

// The AI agents of the clinic. Clara, Helena and Luciano come from Auris; on
// the Padrão plan the clinic creates its own from a template, with a look, a
// desk on the map, a role, skills and the roles that may talk to it. They
// only talk to the team, never to patients.
const props = defineProps({
  locks: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['changed']);

const { t } = useI18n();
const agents = ref([]);
const templates = ref([]);
const skills = ref([]);
const roles = ref([]);
const form = ref(null);
const error = ref('');
const saving = ref(false);

const locked = computed(() => props.locks.clinic_agents === true);
const aurisAgents = computed(() =>
  agents.value.filter(a => a.origin === 'auris')
);
const clinicAgents = computed(() =>
  agents.value.filter(a => a.origin === 'clinic')
);
const skillName = id => skills.value.find(s => s.id === id)?.name || '';
const skillIds = keys =>
  skills.value.filter(s => keys.includes(s.key)).map(s => s.id);

const load = async () => {
  const { data } = await VirtualClinicAPI.getAgents();
  agents.value = data.agents;
  templates.value = data.templates;
  skills.value = data.skills;
  roles.value = data.roles;
};

const blank = () => ({
  template: '',
  name: '',
  title: '',
  role: '',
  scope: '',
  instructions: '',
  who_can_talk: ['manager'],
  skill_ids: [],
  enabled: true,
  avatar: {
    sheet: GUEST_SHEETS[clinicAgents.value.length % GUEST_SHEETS.length],
  },
  desk: { slot: (clinicAgents.value.length % GUEST_DESKS.length) + 1 },
});

const edit = agent => {
  error.value = '';
  form.value = agent
    ? {
        ...agent,
        who_can_talk: [...agent.who_can_talk],
        skill_ids: [...agent.skill_ids],
        avatar: { sheet: agent.avatar?.sheet || GUEST_SHEETS[0] },
        desk: { slot: Number(agent.desk?.slot) || 1 },
      }
    : blank();
};

// A template fills what the agent does; everything can be changed after.
const applyTemplate = key => {
  const template = templates.value.find(item => item.key === key);
  if (!template) return;
  Object.assign(form.value, {
    name: template.name,
    title: template.name,
    role: template.role,
    scope: template.scope,
    instructions: template.instructions,
    skill_ids: skillIds(template.skills || []),
  });
};

const toggle = (list, value) => {
  const index = list.indexOf(value);
  if (index === -1) list.push(value);
  else list.splice(index, 1);
};

const save = async () => {
  saving.value = true;
  error.value = '';
  try {
    await VirtualClinicAPI.saveAgent({ ...form.value });
    form.value = null;
    useAlert(t('VIRTUAL_CLINIC.HUB.AGENTS.SAVED'));
    emit('changed');
    await load();
  } catch (e) {
    error.value =
      e.response?.data?.message || t('VIRTUAL_CLINIC.HUB.SAVE_ERROR');
  } finally {
    saving.value = false;
  }
};

const remove = async agent => {
  await VirtualClinicAPI.deleteAgent(agent.key);
  emit('changed');
  await load();
};

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="flex items-center gap-2">
      <p class="flex-1 text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.AGENTS.ABOUT') }}
      </p>
      <LockedButton
        feature="clinic_agents"
        :locked="locked"
        :label="t('VIRTUAL_CLINIC.HUB.AGENTS.NEW')"
        icon="i-lucide-plus"
        @click="edit(null)"
      />
    </div>

    <form
      v-if="form"
      class="grid grid-cols-1 gap-3 p-3 border md:grid-cols-2 rounded-xl border-n-weak"
      @submit.prevent="save"
    >
      <label
        v-if="!form.key"
        class="flex flex-col gap-1 text-xs text-n-slate-11 md:col-span-2"
      >
        {{ t('VIRTUAL_CLINIC.HUB.AGENTS.TEMPLATE') }}
        <select
          v-model="form.template"
          class="px-3 py-2 text-sm border rounded-lg border-n-weak bg-n-solid-2 text-n-slate-12"
          data-field="template"
          @change="applyTemplate(form.template)"
        >
          <option value="">
            {{ t('VIRTUAL_CLINIC.HUB.AGENTS.NO_TEMPLATE') }}
          </option>
          <option v-for="item in templates" :key="item.key" :value="item.key">
            {{ item.name }}
          </option>
        </select>
      </label>
      <input
        v-model="form.name"
        maxlength="40"
        class="px-3 py-2 text-sm border rounded-lg border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.HUB.AGENTS.NAME')"
        data-field="name"
      />
      <input
        v-model="form.title"
        maxlength="40"
        class="px-3 py-2 text-sm border rounded-lg border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.HUB.AGENTS.JOB_TITLE')"
        data-field="title"
      />
      <input
        v-model="form.role"
        maxlength="60"
        class="px-3 py-2 text-sm border rounded-lg border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.HUB.AGENTS.ROLE')"
      />
      <input
        v-model="form.scope"
        maxlength="300"
        class="px-3 py-2 text-sm border rounded-lg md:col-span-2 border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.HUB.AGENTS.SCOPE')"
      />
      <textarea
        v-model="form.instructions"
        rows="3"
        maxlength="2000"
        class="px-3 py-2 text-sm border rounded-lg resize-y md:col-span-2 border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.HUB.AGENTS.INSTRUCTIONS')"
      />
      <label class="flex flex-col gap-1 text-xs text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.AGENTS.LOOK') }}
        <select
          v-model="form.avatar.sheet"
          class="px-3 py-2 text-sm border rounded-lg border-n-weak bg-n-solid-2 text-n-slate-12"
        >
          <option
            v-for="(sheet, index) in GUEST_SHEETS"
            :key="sheet"
            :value="sheet"
          >
            {{
              t('VIRTUAL_CLINIC.HUB.AGENTS.LOOK_OPTION', { number: index + 1 })
            }}
          </option>
        </select>
      </label>
      <label class="flex flex-col gap-1 text-xs text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.AGENTS.DESK') }}
        <select
          v-model.number="form.desk.slot"
          class="px-3 py-2 text-sm border rounded-lg border-n-weak bg-n-solid-2 text-n-slate-12"
        >
          <option
            v-for="(_, index) in GUEST_DESKS"
            :key="index"
            :value="index + 1"
          >
            {{
              t('VIRTUAL_CLINIC.HUB.AGENTS.DESK_OPTION', { number: index + 1 })
            }}
          </option>
        </select>
      </label>
      <fieldset class="flex flex-wrap gap-3">
        <legend class="mb-1 text-xs font-medium text-n-slate-11">
          {{ t('VIRTUAL_CLINIC.HUB.AGENTS.WHO_CAN_TALK') }}
        </legend>
        <label
          v-for="role in roles"
          :key="role"
          class="flex items-center gap-2 text-xs text-n-slate-12"
        >
          <input
            type="checkbox"
            :checked="form.who_can_talk.includes(role)"
            @change="toggle(form.who_can_talk, role)"
          />
          {{ t(`VIRTUAL_CLINIC.HUB.AGENTS.ROLES.${role.toUpperCase()}`) }}
        </label>
      </fieldset>
      <label class="flex items-center gap-2 text-xs text-n-slate-12">
        <input v-model="form.enabled" type="checkbox" />
        {{ t('VIRTUAL_CLINIC.HUB.AGENTS.ENABLED') }}
      </label>
      <fieldset class="flex flex-wrap gap-3 md:col-span-2">
        <legend class="mb-1 text-xs font-medium text-n-slate-11">
          {{ t('VIRTUAL_CLINIC.HUB.AGENTS.SKILLS') }}
        </legend>
        <label
          v-for="skill in skills"
          :key="skill.id"
          class="flex items-center gap-2 text-xs text-n-slate-12"
        >
          <input
            type="checkbox"
            :checked="form.skill_ids.includes(skill.id)"
            @change="toggle(form.skill_ids, skill.id)"
          />
          {{ skill.name }}
        </label>
      </fieldset>
      <p v-if="error" class="text-xs md:col-span-2 text-n-ruby-11" data-error>
        {{ error }}
      </p>
      <div class="flex justify-end gap-2 md:col-span-2">
        <Button
          type="button"
          variant="ghost"
          size="sm"
          :label="t('VIRTUAL_CLINIC.HUB.CANCEL')"
          @click="form = null"
        />
        <Button
          type="submit"
          size="sm"
          :label="t('VIRTUAL_CLINIC.HUB.SAVE')"
          :is-loading="saving"
          :disabled="!form.name.trim()"
        />
      </div>
    </form>

    <section class="flex flex-col gap-2">
      <article
        v-for="agent in [...clinicAgents, ...aurisAgents]"
        :key="agent.key"
        class="flex items-start gap-3 p-3 rounded-xl bg-n-alpha-1"
        :data-origin="agent.origin"
      >
        <span
          class="grid text-sm font-semibold rounded-full size-9 shrink-0 place-items-center bg-n-teal-3 text-n-teal-11"
        >
          {{ agent.name.charAt(0) }}
        </span>
        <div class="flex flex-col flex-1 min-w-0 gap-0.5">
          <span class="text-sm font-medium text-n-slate-12">
            {{ agent.name }}
            <span class="ml-1 text-xs font-normal text-n-slate-11">{{
              agent.title || agent.role
            }}</span>
            <span v-if="!agent.enabled" class="ml-1 text-xs text-n-slate-10">
              {{ t('VIRTUAL_CLINIC.HUB.AGENTS.OFF') }}
            </span>
          </span>
          <p class="text-xs text-n-slate-11">{{ agent.scope }}</p>
          <p class="text-xs text-n-slate-10">
            {{ agent.skill_ids.map(skillName).filter(Boolean).join(' · ') }}
          </p>
        </div>
        <template v-if="agent.origin === 'clinic'">
          <Button
            icon="i-lucide-pencil"
            variant="ghost"
            size="xs"
            :disabled="locked"
            @click="edit(agent)"
          />
          <Button
            icon="i-lucide-trash-2"
            variant="ghost"
            color="ruby"
            size="xs"
            :disabled="locked"
            @click="remove(agent)"
          />
        </template>
        <span v-else class="text-xs text-n-slate-10">
          {{ t('VIRTUAL_CLINIC.HUB.AGENTS.BY_AURIS') }}
        </span>
      </article>
    </section>
  </div>
</template>
