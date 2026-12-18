<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';
import LockedButton from './LockedButton.vue';

// "O que a IA lembra": what the AI team keeps for the next conversations.
// Everyone sees it; editing and deleting are Padrão features (on Free an
// LGPD request goes to Auris support).
const props = defineProps({
  locks: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const memories = ref([]);
const limit = ref(0);
const count = ref(0);
const editing = ref(null);
const error = ref('');

const locked = computed(() => props.locks.memory_edit === true);

const load = async () => {
  const { data } = await VirtualClinicAPI.getMemories();
  memories.value = data.memories;
  limit.value = data.limit;
  count.value = data.count;
};

const edit = memory => {
  error.value = '';
  editing.value = memory
    ? { id: memory.id, text: memory.text, scope: memory.scope }
    : { text: '', scope: 'clinic' };
};

const save = async () => {
  error.value = '';
  try {
    await VirtualClinicAPI.saveMemory(editing.value);
    editing.value = null;
    await load();
  } catch (e) {
    error.value =
      e.response?.data?.message || t('VIRTUAL_CLINIC.HUB.SAVE_ERROR');
  }
};

const remove = async memory => {
  await VirtualClinicAPI.deleteMemory(memory.id);
  await load();
};

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="flex items-center gap-2">
      <p class="flex-1 text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.MEMORY.ABOUT', { count, limit }) }}
      </p>
      <LockedButton
        feature="memory_edit"
        :locked="locked"
        :label="t('VIRTUAL_CLINIC.HUB.MEMORY.NEW')"
        icon="i-lucide-plus"
        @click="edit(null)"
      />
    </div>
    <p v-if="locked" class="text-xs text-n-slate-10">
      {{ t('VIRTUAL_CLINIC.HUB.MEMORY.FREE_LGPD') }}
    </p>
    <div
      class="flex items-center justify-between gap-3 p-3 border rounded-xl border-n-weak"
      data-history-search
    >
      <p class="text-xs text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.MEMORY.HISTORY_SEARCH') }}
      </p>
      <LockedButton
        v-if="locks.history_search"
        feature="history_search"
        locked
        variant="faded"
        size="xs"
        :label="t('VIRTUAL_CLINIC.HUB.MEMORY.HISTORY_SEARCH_UNLOCK')"
      />
    </div>

    <form
      v-if="editing"
      class="flex flex-col gap-2 p-3 border rounded-xl border-n-weak"
      @submit.prevent="save"
    >
      <textarea
        v-model="editing.text"
        rows="2"
        maxlength="300"
        class="px-3 py-2 text-sm border rounded-lg resize-y border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="t('VIRTUAL_CLINIC.HUB.MEMORY.PLACEHOLDER')"
        data-field="text"
      />
      <select
        v-if="!editing.id"
        v-model="editing.scope"
        class="px-3 py-2 text-sm border rounded-lg border-n-weak bg-n-solid-2 text-n-slate-12"
      >
        <option value="clinic">
          {{ t('VIRTUAL_CLINIC.HUB.MEMORY.SCOPES.CLINIC') }}
        </option>
        <option value="user">
          {{ t('VIRTUAL_CLINIC.HUB.MEMORY.SCOPES.USER') }}
        </option>
      </select>
      <p v-if="error" class="text-xs text-n-ruby-11" data-error>{{ error }}</p>
      <div class="flex justify-end gap-2">
        <Button
          type="button"
          variant="ghost"
          size="sm"
          :label="t('VIRTUAL_CLINIC.HUB.CANCEL')"
          @click="editing = null"
        />
        <Button type="submit" size="sm" :label="t('VIRTUAL_CLINIC.HUB.SAVE')" />
      </div>
    </form>

    <p v-if="!memories.length" class="text-sm text-n-slate-10">
      {{ t('VIRTUAL_CLINIC.HUB.MEMORY.EMPTY') }}
    </p>
    <ul class="flex flex-col gap-2">
      <li
        v-for="memory in memories"
        :key="memory.id"
        class="flex items-start gap-3 p-3 rounded-xl bg-n-alpha-1"
        data-memory
      >
        <div class="flex flex-col flex-1 min-w-0 gap-0.5">
          <p class="text-sm text-n-slate-12">{{ memory.text }}</p>
          <p class="text-xs text-n-slate-10">
            {{
              t(
                `VIRTUAL_CLINIC.HUB.MEMORY.SCOPES.${memory.scope.toUpperCase()}`
              )
            }}
            ·
            {{
              t(
                `VIRTUAL_CLINIC.HUB.MEMORY.ORIGINS.${memory.origin.toUpperCase()}`
              )
            }}
          </p>
        </div>
        <LockedButton
          feature="memory_edit"
          :locked="locked"
          icon="i-lucide-pencil"
          variant="ghost"
          size="xs"
          @click="edit(memory)"
        />
        <LockedButton
          feature="memory_edit"
          :locked="locked"
          icon="i-lucide-trash-2"
          variant="ghost"
          size="xs"
          data-delete
          @click="remove(memory)"
        />
      </li>
    </ul>
  </div>
</template>
