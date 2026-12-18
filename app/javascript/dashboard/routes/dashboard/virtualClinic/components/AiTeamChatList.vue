<script setup>
import { computed, onMounted } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useVirtualClinicConfig } from '../composables/useVirtualClinicConfig';
import { roleText } from '../teamStatus';

// "Equipe de IA" at the bottom of the chat list: a click opens the talk with
// the teammate right here, in full screen. Without the chat (no MCP or no
// OpenAI key) it goes to the map, where the teammate's ⓘ says why.
const route = useRoute();
const router = useRouter();
const { t } = useI18n();
const { configs, load } = useVirtualClinicConfig();

onMounted(() => load(route.params.accountId));

// Only the teammates the user's access profile lets them talk to.
const chatMembers = computed(() =>
  (configs.value[route.params.accountId]?.members || []).filter(
    member => member.chat_access
  )
);

const openMember = persona =>
  router.push(
    chatMembers.value.find(member => member.persona === persona)?.chat_enabled
      ? {
          name: 'internal_chat_ai',
          params: { accountId: route.params.accountId, persona },
        }
      : {
          name: 'virtual_clinic_index',
          params: { accountId: route.params.accountId },
          query: { member: persona },
        }
  );
</script>

<template>
  <div v-if="chatMembers.length" class="mb-3">
    <h3
      class="flex items-center gap-1.5 px-2 py-1 text-xs font-semibold uppercase tracking-wider text-n-slate-10"
    >
      <Icon icon="i-lucide-sparkles" class="size-3" />
      {{ t('VIRTUAL_CLINIC.AI_TEAM.CHAT_SECTION') }}
    </h3>
    <button
      v-for="member in chatMembers"
      :key="member.persona"
      type="button"
      class="flex w-full items-center gap-2 rounded-lg px-2 py-1.5 text-sm"
      :class="
        route.params.persona === member.persona
          ? 'bg-n-alpha-2 text-n-slate-12 font-medium'
          : 'text-n-slate-11 hover:bg-n-alpha-1 hover:text-n-slate-12'
      "
      @click="openMember(member.persona)"
    >
      <span
        class="grid text-[10px] font-semibold rounded-full size-5 place-items-center bg-n-teal-3 text-n-teal-11"
      >
        {{ member.name.charAt(0) }}
      </span>
      <span class="flex-1 text-left truncate">
        {{ member.name }} ·
        {{ roleText(member, t) }}
      </span>
    </button>
  </div>
</template>
