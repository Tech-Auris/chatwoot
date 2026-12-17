<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { debounce } from '@chatwoot/utils';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import PatientsAPI from 'dashboard/api/patients';
import ContactAPI from 'dashboard/api/contacts';
import {
  isValidCpf,
  toPatientForm,
  toPatientPayload,
} from 'shared/helpers/patientHelper';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ConversationCard from 'dashboard/components-next/Conversation/ConversationCard/ConversationCard.vue';
import PatientForm from 'dashboard/components-next/Contacts/ContactPatients/PatientForm.vue';

// Prontuário → Pacientes → a patient: the data, the contact it is linked to and that
// contact's conversations (the attendance side). Also creates a patient (no :patientId).
const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { checkFeatureAccess } = usePolicy();
const canViewPii = checkFeatureAccess('contacts.view_pii');
const { hasExternalErp } = useErpPlan();

const form = ref(toPatientForm({}, canViewPii));
const contact = ref(null);
const savedContactId = ref(null);
const loading = ref(false);
const saving = ref(false);
const confirmingDelete = ref(false);

const patientId = computed(() => route.params.patientId);
const isNew = computed(() => !patientId.value);

const load = async () => {
  confirmingDelete.value = false;
  if (isNew.value) {
    form.value = toPatientForm({}, canViewPii);
    contact.value = null;
    savedContactId.value = null;
    return;
  }
  loading.value = true;
  try {
    const { data } = await PatientsAPI.show(patientId.value);
    form.value = toPatientForm(data.payload, canViewPii);
    contact.value = data.payload.contact || null;
    savedContactId.value = form.value.contactId;
  } finally {
    loading.value = false;
  }
};
watch(patientId, load, { immediate: true });

// The linked contact's conversations, through the contact conversations store.
const conversationsOf = useMapGetter(
  'contactConversations/getAllConversationsByContactId'
);
const conversationsMeta = useMapGetter(
  'contactConversations/getContactConversationMeta'
);
const conversationsUiFlags = useMapGetter('contactConversations/getUIFlags');
const contactsById = useMapGetter('contacts/getContactById');
const inboxById = useMapGetter('inboxes/getInboxById');
const accountLabels = useMapGetter('labels/getLabels');

const conversations = computed(() =>
  contact.value ? conversationsOf.value(contact.value.id) : []
);
const hasMoreConversations = computed(
  () => !!contact.value && conversationsMeta.value(contact.value.id)?.hasMore
);

watch(
  () => contact.value?.id,
  contactId => {
    if (!contactId) return;
    store.dispatch('contacts/show', { id: contactId });
    store.dispatch('contactConversations/get', contactId);
  }
);
const loadMoreConversations = () =>
  store.dispatch('contactConversations/fetchMore', contact.value.id);

// Linking a contact: search, pick, then Save.
const contactQuery = ref('');
const contactResults = ref([]);
const searchingContacts = ref(false);
const searchContacts = debounce(async query => {
  if (!query.trim()) {
    contactResults.value = [];
    return;
  }
  searchingContacts.value = true;
  try {
    const { data } = await ContactAPI.search(query.trim());
    contactResults.value = data.payload.slice(0, 8);
  } finally {
    searchingContacts.value = false;
  }
}, 400);
watch(contactQuery, searchContacts);

const linkContact = picked => {
  contact.value = {
    id: picked.id,
    name: picked.name,
    phone_number: picked.phone_number,
    thumbnail: picked.thumbnail,
  };
  form.value.contactId = picked.id;
  contactQuery.value = '';
  contactResults.value = [];
};
const unlinkContact = () => {
  contact.value = null;
  form.value.contactId = null;
};
const contactChanged = computed(
  () => !isNew.value && savedContactId.value !== form.value.contactId
);

const cpfInvalid = computed(
  () => !!form.value.cpf && !isValidCpf(form.value.cpf)
);
const canSave = computed(() => !!form.value.name.trim() && !cpfInvalid.value);

const errorMessage = error =>
  error.response?.data?.attributes?.includes('cpf')
    ? t('PATIENT_PAGE.CPF_INVALID')
    : error.response?.data?.message || t('PATIENT_PAGE.ERROR');

const save = async () => {
  if (!canSave.value) return;
  saving.value = true;
  try {
    const payload = toPatientPayload(form.value);
    if (isNew.value) {
      const { data } = await PatientsAPI.create(payload);
      useAlert(t('PATIENT_PAGE.CREATED'));
      router.replace({
        name: 'management_patient_show',
        params: { patientId: data.payload.id },
      });
      return;
    }
    const { data } = await PatientsAPI.update(patientId.value, payload);
    form.value = toPatientForm(data.payload, canViewPii);
    contact.value = data.payload.contact || null;
    savedContactId.value = form.value.contactId;
    useAlert(t('PATIENT_PAGE.SAVED'));
  } catch (error) {
    useAlert(errorMessage(error));
  } finally {
    saving.value = false;
  }
};

const remove = async () => {
  if (!confirmingDelete.value) {
    confirmingDelete.value = true;
    return;
  }
  try {
    await PatientsAPI.delete(patientId.value);
    useAlert(t('PATIENT_PAGE.DELETED'));
    router.push({ name: 'management_patients' });
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const contactRoute = computed(() => ({
  name: 'contacts_edit',
  params: { contactId: contact.value?.id },
}));
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-solid-1">
    <div class="flex items-center gap-3 px-6 pt-5 pb-4 border-b border-n-weak">
      <Button
        :label="t('PATIENT_PAGE.BACK')"
        icon="i-lucide-chevron-left"
        size="sm"
        variant="ghost"
        color="slate"
        @click="router.push({ name: 'management_patients' })"
      />
      <h1
        class="m-0 text-2xl font-semibold leading-tight truncate text-n-slate-12"
      >
        {{ isNew ? t('PATIENT_PAGE.NEW_TITLE') : form.name }}
      </h1>
    </div>

    <div v-if="loading" class="flex justify-center py-10 text-n-slate-11">
      <Spinner />
    </div>
    <div
      v-else
      class="grid flex-1 min-h-0 grid-cols-1 overflow-auto lg:grid-cols-2 lg:overflow-hidden"
    >
      <div class="flex flex-col gap-6 p-6 lg:overflow-auto">
        <section class="flex flex-col gap-3">
          <h2 class="m-0 text-base font-medium text-n-slate-12">
            {{ t('PATIENT_PAGE.DATA') }}
          </h2>
          <PatientForm v-if="canViewPii" v-model="form" />
          <div v-else class="flex flex-col gap-1 text-sm text-n-slate-11">
            <span class="font-medium text-n-slate-12">{{ form.name }}</span>
            <span>{{ form.healthInsurance }}</span>
            <span v-if="hasExternalErp">{{ form.erpPatientId }}</span>
          </div>
        </section>

        <section class="flex flex-col gap-3">
          <h2 class="m-0 text-base font-medium text-n-slate-12">
            {{ t('PATIENT_PAGE.CONTACT.TITLE') }}
          </h2>
          <div
            v-if="contact"
            class="flex items-center gap-3 p-3 border rounded-xl border-n-weak"
          >
            <Avatar
              :src="contact.thumbnail"
              :name="contact.name"
              :size="32"
              rounded-full
            />
            <div class="flex flex-col flex-1 min-w-0">
              <span class="text-sm font-medium truncate text-n-slate-12">
                {{ contact.name }}
              </span>
              <span class="text-xs text-n-slate-11">
                {{ contact.phone_number }}
              </span>
            </div>
            <router-link :to="contactRoute">
              <Button
                :label="t('PATIENT_PAGE.CONTACT.OPEN')"
                size="sm"
                variant="faded"
                color="slate"
              />
            </router-link>
            <Button
              v-if="canViewPii"
              :label="t('PATIENT_PAGE.CONTACT.UNLINK')"
              size="sm"
              variant="ghost"
              color="ruby"
              @click="unlinkContact"
            />
          </div>
          <template v-else>
            <p class="mb-0 text-sm text-n-slate-11">
              {{ t('PATIENT_PAGE.CONTACT.NONE') }}
            </p>
            <div v-if="canViewPii" class="flex flex-col gap-1">
              <Input
                v-model="contactQuery"
                :placeholder="t('PATIENT_PAGE.CONTACT.SEARCH')"
              />
              <Spinner v-if="searchingContacts" class="text-n-slate-11" />
              <p
                v-else-if="contactQuery.trim() && !contactResults.length"
                class="mb-0 text-xs text-n-slate-11"
              >
                {{ t('PATIENT_PAGE.CONTACT.NO_RESULTS') }}
              </p>
              <button
                v-for="result in contactResults"
                :key="result.id"
                type="button"
                class="flex items-center gap-2 px-2 py-1.5 text-left rounded-lg hover:bg-n-alpha-1"
                @click="linkContact(result)"
              >
                <Avatar
                  :src="result.thumbnail"
                  :name="result.name"
                  :size="20"
                  rounded-full
                />
                <span class="text-sm text-n-slate-12">{{ result.name }}</span>
                <span class="text-xs text-n-slate-11">
                  {{ result.phone_number }}
                </span>
              </button>
            </div>
          </template>
          <p v-if="contactChanged" class="mb-0 text-xs text-n-amber-11">
            {{ t('PATIENT_PAGE.CONTACT.SAVE_HINT') }}
          </p>
        </section>

        <div v-if="canViewPii" class="flex items-center gap-2">
          <Button
            :label="isNew ? t('PATIENT_PAGE.CREATE') : t('PATIENT_PAGE.SAVE')"
            :is-loading="saving"
            :disabled="!canSave"
            @click="save"
          />
          <Button
            v-if="!isNew"
            :label="
              confirmingDelete
                ? t('PATIENT_PAGE.CONFIRM_DELETE')
                : t('PATIENT_PAGE.DELETE')
            "
            variant="ghost"
            color="ruby"
            @click="remove"
          />
        </div>
      </div>

      <section
        class="flex flex-col gap-3 p-6 border-t lg:border-t-0 lg:border-l border-n-weak lg:overflow-auto"
      >
        <h2 class="m-0 text-base font-medium text-n-slate-12">
          {{ t('PATIENT_PAGE.CONVERSATIONS.TITLE') }}
        </h2>
        <p v-if="!contact" class="mb-0 text-sm text-n-slate-11">
          {{ t('PATIENT_PAGE.CONVERSATIONS.NO_CONTACT') }}
        </p>
        <div
          v-else-if="conversationsUiFlags.isFetching"
          class="flex justify-center py-6 text-n-slate-11"
        >
          <Spinner />
        </div>
        <p
          v-else-if="!conversations.length"
          class="mb-0 text-sm text-n-slate-11"
        >
          {{ t('PATIENT_PAGE.CONVERSATIONS.EMPTY') }}
        </p>
        <template v-else>
          <div class="divide-y divide-n-weak">
            <ConversationCard
              v-for="conversation in conversations"
              :key="conversation.id"
              :conversation="conversation"
              :contact="contactsById(conversation.meta.sender.id)"
              :state-inbox="inboxById(conversation.inboxId)"
              :account-labels="accountLabels"
              class="rounded-none hover:rounded-xl hover:bg-n-alpha-1"
            />
          </div>
          <Button
            v-if="hasMoreConversations"
            :label="t('PATIENT_PAGE.CONVERSATIONS.LOAD_MORE')"
            :is-loading="conversationsUiFlags.isFetchingMore"
            size="sm"
            variant="faded"
            color="slate"
            class="self-center"
            @click="loadMoreConversations"
          />
        </template>
      </section>
    </div>
  </div>
</template>
