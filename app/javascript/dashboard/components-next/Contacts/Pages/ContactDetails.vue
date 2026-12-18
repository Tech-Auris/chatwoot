<script setup>
import { computed, ref, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { dynamicTime } from 'shared/helpers/timeHelper';

import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ContactLabels from 'dashboard/components-next/Contacts/ContactLabels/ContactLabels.vue';
import ContactsForm from 'dashboard/components-next/Contacts/ContactsForm/ContactsForm.vue';
import ConfirmContactDeleteDialog from 'dashboard/components-next/Contacts/ContactsForm/ConfirmContactDeleteDialog.vue';
import MarketingOptOutToggle from 'dashboard/components-next/Contacts/MarketingOptOutToggle.vue';
import AiDisabledToggle from 'dashboard/components-next/Contacts/AiDisabledToggle.vue';
import ContactPatients from 'dashboard/components-next/Contacts/ContactPatients/ContactPatients.vue';
import SectionCard from 'dashboard/components-next/section-card/SectionCard.vue';
import Policy from 'dashboard/components/policy.vue';
import { usePolicy } from 'dashboard/composables/usePolicy';

const props = defineProps({
  selectedContact: {
    type: Object,
    required: true,
  },
});

const emit = defineEmits(['goToContactsList']);

const { t } = useI18n();
const store = useStore();
const { checkFeatureAccess } = usePolicy();
const canViewPii = checkFeatureAccess('contacts.view_pii');

const confirmDeleteContactDialogRef = ref(null);

const avatarFile = ref(null);
const avatarUrl = ref('');

const contactsFormRef = ref(null);

const uiFlags = useMapGetter('contacts/getUIFlags');
const isUpdating = computed(() => uiFlags.value.isUpdating);

const isFormInvalid = computed(() => contactsFormRef.value?.isFormInvalid);

const contactData = ref({});

const getInitialContactData = () => {
  if (!props.selectedContact) return {};
  return { ...props.selectedContact };
};

onMounted(() => {
  Object.assign(contactData.value, getInitialContactData());
});

const createdAt = computed(() => {
  return contactData.value?.createdAt
    ? dynamicTime(contactData.value.createdAt)
    : '';
});

const lastActivityAt = computed(() => {
  return contactData.value?.lastActivityAt
    ? dynamicTime(contactData.value.lastActivityAt)
    : '';
});

const avatarSrc = computed(() => {
  return avatarUrl.value ? avatarUrl.value : contactData.value?.thumbnail;
});

const handleFormUpdate = updatedData => {
  Object.assign(contactData.value, updatedData);
};

const updateContact = async () => {
  try {
    const { customAttributes, ...basicContactData } = contactData.value;
    await store.dispatch('contacts/update', basicContactData);
    await store.dispatch(
      'contacts/fetchContactableInbox',
      props.selectedContact.id
    );
    useAlert(t('CONTACTS_LAYOUT.CARD.EDIT_DETAILS_FORM.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('CONTACTS_LAYOUT.CARD.EDIT_DETAILS_FORM.ERROR_MESSAGE'));
  }
};

const openConfirmDeleteContactDialog = () => {
  confirmDeleteContactDialogRef.value?.dialogRef.open();
};

const handleAvatarUpload = async ({ file, url }) => {
  avatarFile.value = file;
  avatarUrl.value = url;

  try {
    await store.dispatch('contacts/update', {
      ...contactsFormRef.value?.state,
      avatar: file,
      isFormData: true,
    });
    useAlert(t('CONTACTS_LAYOUT.DETAILS.AVATAR.UPLOAD.SUCCESS_MESSAGE'));
  } catch {
    useAlert(t('CONTACTS_LAYOUT.DETAILS.AVATAR.UPLOAD.ERROR_MESSAGE'));
  }
};

const handleAvatarDelete = async () => {
  try {
    if (props.selectedContact && props.selectedContact.id) {
      await store.dispatch('contacts/deleteAvatar', props.selectedContact.id);
      useAlert(t('CONTACTS_LAYOUT.DETAILS.AVATAR.DELETE.SUCCESS_MESSAGE'));
    }
    avatarFile.value = null;
    avatarUrl.value = '';
    contactData.value.thumbnail = null;
  } catch (error) {
    useAlert(
      error.message
        ? error.message
        : t('CONTACTS_LAYOUT.DETAILS.AVATAR.DELETE.ERROR_MESSAGE')
    );
  }
};
</script>

<template>
  <div class="flex flex-col items-stretch gap-4 pb-6">
    <SectionCard
      :title="t('CONTACTS_LAYOUT.DETAILS.SECTIONS.PROFILE')"
      icon="i-lucide-user-round"
    >
      <div class="flex flex-col items-start gap-6">
        <div class="flex flex-col items-start gap-3">
          <Avatar
            :src="avatarSrc || ''"
            :name="selectedContact?.name || ''"
            :size="72"
            :allow-upload="canViewPii"
            :class="{ 'blur-[2px]': !canViewPii }"
            @upload="handleAvatarUpload"
            @delete="handleAvatarDelete"
          />
          <div class="flex flex-col gap-1">
            <h3 class="text-base font-medium text-n-slate-12">
              {{ selectedContact?.name }}
              <span
                v-if="!canViewPii"
                class="px-1.5 ml-1 text-xs font-normal rounded-md bg-n-alpha-2 text-n-slate-11"
              >
                {{ t('CONTACT_PANEL.PROTECTED') }}
              </span>
            </h3>
            <p
              v-if="!canViewPii"
              class="flex items-center gap-1.5 mb-0 text-xs text-n-slate-11"
            >
              <span class="i-lucide-shield-check text-sm" />
              {{ t('CONTACT_PANEL.PROTECTED_NOTICE') }}
            </p>
            <div class="flex flex-col gap-1.5">
              <span
                v-if="selectedContact?.identifier"
                class="inline-flex items-center gap-1 text-sm text-n-slate-11"
              >
                <span class="i-ph-user-gear text-n-slate-10 size-4" />
                {{ selectedContact?.identifier }}
              </span>
              <span
                class="inline-flex items-center gap-1 text-sm text-n-slate-11"
              >
                <span
                  v-if="selectedContact?.identifier"
                  class="i-ph-activity text-n-slate-10 size-4"
                />
                {{
                  $t('CONTACTS_LAYOUT.DETAILS.CREATED_AT', { date: createdAt })
                }}
                •
                {{
                  $t('CONTACTS_LAYOUT.DETAILS.LAST_ACTIVITY', {
                    date: lastActivityAt,
                  })
                }}
              </span>
            </div>
          </div>
          <ContactLabels :contact-id="selectedContact?.id" />
        </div>
        <ContactsForm
          ref="contactsFormRef"
          :contact-data="contactData"
          is-details-view
          @update="handleFormUpdate"
        />
        <Button
          :label="t('CONTACTS_LAYOUT.CARD.EDIT_DETAILS_FORM.UPDATE_BUTTON')"
          size="sm"
          :is-loading="isUpdating"
          :disabled="isUpdating || isFormInvalid"
          @click="updateContact"
        />
      </div>
    </SectionCard>
    <ContactPatients
      v-if="selectedContact?.id"
      :contact-id="selectedContact.id"
    />
    <SectionCard
      v-if="selectedContact?.id"
      :title="t('CONTACTS_LAYOUT.DETAILS.SECTIONS.PREFERENCES')"
      icon="i-lucide-sliders-horizontal"
    >
      <div class="flex flex-col gap-3">
        <MarketingOptOutToggle :contact-id="selectedContact.id" />
        <AiDisabledToggle :contact-id="selectedContact.id" />
      </div>
    </SectionCard>
    <Policy
      :permissions="['administrator', 'agent']"
      feature-access="contacts.delete"
    >
      <SectionCard
        :title="t('CONTACTS_LAYOUT.DETAILS.DELETE_CONTACT')"
        :description="t('CONTACTS_LAYOUT.DETAILS.DELETE_CONTACT_DESCRIPTION')"
        icon="i-lucide-trash-2"
        tone="destructive"
      >
        <Button
          :label="t('CONTACTS_LAYOUT.DETAILS.DELETE_CONTACT')"
          color="ruby"
          size="sm"
          @click="openConfirmDeleteContactDialog"
        />
      </SectionCard>
      <ConfirmContactDeleteDialog
        ref="confirmDeleteContactDialogRef"
        :selected-contact="selectedContact"
        @go-to-contacts-list="emit('goToContactsList')"
      />
    </Policy>
  </div>
</template>
