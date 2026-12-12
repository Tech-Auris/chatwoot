<script setup>
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';

// Which AI teammates the clinic uses. One turned off leaves the map, the
// lists and the chat for everyone; Clara (the front desk) is always on.
const props = defineProps({
  // `[{ persona, name, enabled, can_disable }]` from the config.
  roster: { type: Array, required: true },
  // The clinic layout (useClinicLayout), where the choice is saved.
  editor: { type: Object, required: true },
});
const emit = defineEmits(['close', 'saved']);

const { t } = useI18n();
const dialog = ref(null);
const saving = ref(false);
const enabled = ref(
  Object.fromEntries(props.roster.map(m => [m.persona, m.enabled]))
);

const save = async () => {
  const changes = Object.fromEntries(
    props.roster
      .filter(m => m.enabled !== enabled.value[m.persona])
      .map(m => [
        m.persona,
        { enabled: enabled.value[m.persona] ? undefined : false },
      ])
  );
  if (!Object.keys(changes).length) {
    dialog.value.close();
    return;
  }
  saving.value = true;
  try {
    await props.editor.saveTeams(changes);
    emit('saved');
    useAlert(t('VIRTUAL_CLINIC.TEAM_SETTINGS.SAVED'));
    dialog.value.close();
  } catch {
    useAlert(t('VIRTUAL_CLINIC.TEAM_SETTINGS.SAVE_ERROR'));
  } finally {
    saving.value = false;
  }
};

onMounted(() => dialog.value.open());
</script>

<template>
  <Dialog
    ref="dialog"
    width="md"
    :title="t('VIRTUAL_CLINIC.TEAM_SETTINGS.TITLE')"
    :description="t('VIRTUAL_CLINIC.TEAM_SETTINGS.DESCRIPTION')"
    :confirm-button-label="t('VIRTUAL_CLINIC.TEAM_SETTINGS.SAVE')"
    :is-loading="saving"
    @confirm="save"
    @close="emit('close')"
  >
    <ul class="flex flex-col divide-y divide-n-weak">
      <li
        v-for="member in roster"
        :key="member.persona"
        class="flex items-center gap-3 py-3"
      >
        <span
          class="grid text-sm font-semibold rounded-full size-9 shrink-0 place-items-center bg-n-teal-3 text-n-teal-11"
        >
          {{ member.name.charAt(0) }}
        </span>
        <span class="flex flex-col flex-1 min-w-0">
          <span class="text-sm font-medium text-n-slate-12">
            {{ member.name }}
            <span class="ml-1 font-normal text-n-slate-11">
              {{ t(`VIRTUAL_CLINIC.PERSONAS.${member.persona.toUpperCase()}`) }}
            </span>
          </span>
          <span class="text-xs text-n-slate-11">
            {{
              member.can_disable
                ? t(
                    `VIRTUAL_CLINIC.TEAM_SETTINGS.ABOUT.${member.persona.toUpperCase()}`
                  )
                : t('VIRTUAL_CLINIC.TEAM_SETTINGS.ALWAYS_ON')
            }}
          </span>
        </span>
        <Switch
          v-model="enabled[member.persona]"
          :disabled="!member.can_disable"
          :class="member.can_disable ? '' : 'opacity-50'"
          :data-persona="member.persona"
        />
      </li>
    </ul>
  </Dialog>
</template>
