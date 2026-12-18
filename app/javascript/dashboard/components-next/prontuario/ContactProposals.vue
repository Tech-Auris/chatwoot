<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import QuotesAPI from 'dashboard/api/quotes';
import PatientsAPI from 'dashboard/api/patients';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import {
  formatCents,
  STATUS_CLASSES,
} from 'dashboard/routes/dashboard/management/proposals/proposalMath';

// The contact's proposals in the conversation panel (Padrão plan), with
// "Nova proposta" for the contact's patient from this conversation (a contact
// without a patient gets one, with the contact's name).
const props = defineProps({
  contact: { type: Object, required: true },
  conversationId: { type: [String, Number], required: true },
});

const { t } = useI18n();
const router = useRouter();
const { accountScopedRoute } = useAccount();

const quotes = ref([]);
const patientId = ref(null);
const loading = ref(false);

const fetchProposals = async () => {
  loading.value = true;
  try {
    const [{ data: quoteData }, { data: patientData }] = await Promise.all([
      QuotesAPI.list({ contact_id: props.contact.id }),
      PatientsAPI.forContact(props.contact.id),
    ]);
    quotes.value = quoteData.payload;
    patientId.value = patientData.payload[0]?.id || null;
  } catch {
    quotes.value = [];
  } finally {
    loading.value = false;
  }
};

watch(() => props.contact.id, fetchProposals, { immediate: true });

const quoteRoute = (quoteId, query) =>
  accountScopedRoute('management_proposal_show', { quoteId }, query);

const newProposal = async () => {
  if (!patientId.value) {
    const { data } = await PatientsAPI.create({
      full_name: props.contact.name,
      contact_id: props.contact.id,
    });
    patientId.value = data.payload.id;
  }
  router.push(
    quoteRoute('new', {
      patient_id: patientId.value,
      conversation_id: props.conversationId,
    })
  );
};
</script>

<template>
  <div class="flex flex-col gap-2 px-2 pb-2">
    <Spinner v-if="loading" class="self-center" />
    <template v-else>
      <p v-if="!quotes.length" class="m-0 text-sm text-n-slate-11">
        {{ t('PROPOSALS.PANEL.EMPTY') }}
      </p>
      <router-link
        v-for="quote in quotes"
        :key="quote.id"
        :to="quoteRoute(quote.id)"
        class="flex items-center justify-between gap-2 px-3 py-2 rounded-lg outline outline-1 outline-n-weak hover:bg-n-alpha-1"
      >
        <span class="flex items-center gap-2 text-sm text-n-slate-12">
          {{ quote.display_number }}
          <span
            class="px-2 text-xs leading-5 rounded"
            :class="STATUS_CLASSES[quote.status]"
          >
            {{ t(`PROPOSALS.STATUS.${quote.status}`) }}
          </span>
        </span>
        <span class="text-sm font-medium text-n-slate-12">
          {{ formatCents(quote.total_cents) }}
        </span>
      </router-link>
      <Button
        :label="t('PROPOSALS.PANEL.NEW')"
        icon="i-lucide-plus"
        variant="link"
        size="sm"
        class="self-start"
        @click="newProposal"
      />
    </template>
  </div>
</template>
