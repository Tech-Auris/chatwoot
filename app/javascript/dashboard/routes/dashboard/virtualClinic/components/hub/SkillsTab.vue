<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';
import LockedButton from './LockedButton.vue';

// The skills of the AI team: the Auris ones (read-only, both plans) and,
// on Padrão, the clinic's own: what to do, with which tools, for which agents.
const props = defineProps({
  locks: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['changed']);

const { t, te } = useI18n();
const skills = ref([]);
const tools = ref([]);
const agents = ref([]);
const form = ref(null);
const error = ref('');
const saving = ref(false);

const locked = computed(() => props.locks.clinic_skills === true);
const aurisSkills = computed(() =>
  skills.value.filter(s => s.origin === 'auris')
);
const clinicSkills = computed(() =>
  skills.value.filter(s => s.origin === 'clinic')
);

const toolLabel = name => {
  const key = `VIRTUAL_CLINIC.TOOLS.${name.toUpperCase()}`;
  return te(key) ? t(key) : name;
};
const agentName = key => agents.value.find(a => a.key === key)?.name || key;

const load = async () => {
  const { data } = await VirtualClinicAPI.getSkills();
  skills.value = data.skills;
  tools.value = data.tools;
  agents.value = data.agents;
};

const edit = skill => {
  error.value = '';
  form.value = skill
    ? {
        ...skill,
        tool_keys: [...skill.tool_keys],
        agent_keys: [...skill.agent_keys],
      }
    : { name: '', instructions: '', tool_keys: [], agent_keys: [] };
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
    const { id, name, instructions } = form.value;
    await VirtualClinicAPI.saveSkill({
      id,
      name,
      instructions,
      tool_keys: form.value.tool_keys,
      agent_keys: form.value.agent_keys,
    });
    form.value = null;
    useAlert(t('VIRTUAL_CLINIC.HUB.SKILLS.SAVED'));
    emit('changed');
    await load();
  } catch (e) {
    error.value =
      e.response?.data?.message || t('VIRTUAL_CLINIC.HUB.SAVE_ERROR');
  } finally {
    saving.value = false;
  }
};

const remove = async skill => {
  await VirtualClinicAPI.deleteSkill(skill.id);
  emit('changed');
  await load();
};

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="flex items-center gap-2">
      <p class="flex-1 text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.SKILLS.ABOUT') }}
      </p>
      <LockedButton
        feature="clinic_skills"
        :locked="locked"
        :label="t('VIRTUAL_CLINIC.HUB.SKILLS.NEW')"
        icon="i-lucide-plus"
        @click="edit(null)"
      />
    </div>

    <form
      v-if="form"
      class="flex flex-col gap-3 p-3 border rounded-xl border-n-weak"
      @submit.prevent="save"
    >
      <input
        v-model="form.name"
        class="px-3 py-2 text-sm border rounded-lg border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.HUB.SKILLS.NAME')"
        maxlength="60"
        data-field="name"
      />
      <textarea
        v-model="form.instructions"
        rows="4"
        maxlength="2000"
        class="px-3 py-2 text-sm border rounded-lg resize-y border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.HUB.SKILLS.INSTRUCTIONS')"
        data-field="instructions"
      />
      <p class="text-xs text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.SKILLS.RULES') }}
      </p>
      <fieldset class="flex flex-col gap-1">
        <legend class="mb-1 text-xs font-medium text-n-slate-11">
          {{ t('VIRTUAL_CLINIC.HUB.SKILLS.TOOLS') }}
        </legend>
        <div class="grid grid-cols-2 gap-1 md:grid-cols-3">
          <label
            v-for="tool in tools"
            :key="tool.key"
            class="flex items-center gap-2 text-xs text-n-slate-12"
          >
            <input
              type="checkbox"
              :checked="form.tool_keys.includes(tool.key)"
              @change="toggle(form.tool_keys, tool.key)"
            />
            {{ toolLabel(tool.key) }}
            <span v-if="tool.write" class="text-n-amber-11">
              {{ t('VIRTUAL_CLINIC.HUB.SKILLS.NEEDS_APPROVAL') }}
            </span>
          </label>
        </div>
      </fieldset>
      <fieldset class="flex flex-wrap gap-3">
        <legend class="mb-1 text-xs font-medium text-n-slate-11">
          {{ t('VIRTUAL_CLINIC.HUB.SKILLS.AGENTS') }}
        </legend>
        <label
          v-for="agent in agents"
          :key="agent.key"
          class="flex items-center gap-2 text-xs text-n-slate-12"
        >
          <input
            type="checkbox"
            :checked="form.agent_keys.includes(agent.key)"
            @change="toggle(form.agent_keys, agent.key)"
          />
          {{ agent.name }}
        </label>
      </fieldset>
      <p v-if="error" class="text-xs text-n-ruby-11" data-error>{{ error }}</p>
      <div class="flex justify-end gap-2">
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

    <section v-if="clinicSkills.length" class="flex flex-col gap-2">
      <h3 class="text-xs font-medium text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.SKILLS.CLINIC') }}
      </h3>
      <article
        v-for="skill in clinicSkills"
        :key="skill.id"
        class="flex items-start gap-3 p-3 rounded-xl bg-n-alpha-1"
        data-origin="clinic"
      >
        <div class="flex flex-col flex-1 min-w-0 gap-1">
          <span class="text-sm font-medium text-n-slate-12">
            {{ skill.name }}
            <span class="ml-1 text-xs font-normal text-n-slate-10">
              {{
                t('VIRTUAL_CLINIC.HUB.SKILLS.VERSION', {
                  version: skill.version,
                })
              }}
            </span>
          </span>
          <p class="text-xs whitespace-pre-wrap text-n-slate-11">
            {{ skill.instructions }}
          </p>
          <p class="text-xs text-n-slate-10">
            {{ skill.tool_keys.map(toolLabel).join(' · ') }}
          </p>
          <p class="text-xs text-n-slate-10">
            {{ skill.agent_keys.map(agentName).join(', ') }}
          </p>
        </div>
        <Button
          icon="i-lucide-pencil"
          variant="ghost"
          size="xs"
          :disabled="locked"
          @click="edit(skill)"
        />
        <Button
          icon="i-lucide-trash-2"
          variant="ghost"
          color="ruby"
          size="xs"
          :disabled="locked"
          @click="remove(skill)"
        />
      </article>
    </section>

    <section class="flex flex-col gap-2">
      <h3 class="text-xs font-medium text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.SKILLS.AURIS') }}
      </h3>
      <article
        v-for="skill in aurisSkills"
        :key="skill.id"
        class="flex flex-col gap-1 p-3 rounded-xl bg-n-alpha-1"
        data-origin="auris"
      >
        <span class="text-sm font-medium text-n-slate-12">
          {{ skill.name }}
          <span class="ml-1 text-xs font-normal text-n-slate-10">
            {{ skill.agent_keys.map(agentName).join(', ') }}
          </span>
        </span>
        <p class="text-xs text-n-slate-10">
          {{ skill.tool_keys.map(toolLabel).join(' · ') }}
        </p>
      </article>
    </section>
  </div>
</template>
