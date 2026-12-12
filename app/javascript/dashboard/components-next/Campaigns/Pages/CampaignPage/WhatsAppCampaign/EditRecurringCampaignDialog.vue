<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import CampaignsAPI from 'dashboard/api/campaigns';
import AudiencesAPI from 'dashboard/api/audiences';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import WhatsAppTemplateParser from 'dashboard/components-next/whatsapp/WhatsAppTemplateParser.vue';
import TemplateQualityWarning from 'dashboard/components-next/whatsapp/TemplateQualityWarning.vue';
import {
  templateQualityKey,
  templateQualityBlocksCampaign,
} from 'dashboard/helper/templateQuality';
import CampaignRecurrenceSettings from './CampaignRecurrenceSettings.vue';

// Editing an active recurring campaign: template, saved audience, frequency,
// end and the resend window. The change applies from the next date on; dates
// already sent keep what they were sent with.
const props = defineProps({
  campaign: { type: Object, required: true },
});

const emit = defineEmits(['updated']);

const { t } = useI18n();

const getTemplates = useMapGetter('inboxes/getFilteredWhatsAppTemplates');

const dialogRef = ref(null);
const templateParserRef = ref(null);
const isSaving = ref(false);
const templateId = ref(null);
const savedAudienceId = ref(null);
const recurrenceRule = ref(null);
const resendAfterDays = ref(30);
const savedAudiences = ref([]);

const firstSend = computed(() =>
  props.campaign.scheduled_at
    ? new Date(props.campaign.scheduled_at * 1000)
    : null
);

const templates = computed(() =>
  props.campaign.inbox ? getTemplates.value(props.campaign.inbox.id) : []
);

const templateOptions = computed(() =>
  templates.value.map(template => ({
    value: template.id,
    label: `${template.name} (${template.language})`,
  }))
);

// Empty keeps the template the campaign already has.
const selectedTemplate = computed(() =>
  templates.value.find(template => template.id === templateId.value)
);

const isTemplateBlocked = computed(() =>
  templateQualityBlocksCampaign(templateQualityKey(selectedTemplate.value))
);

const savedAudienceOptions = computed(() =>
  savedAudiences.value.map(audience => ({
    value: audience.id,
    label: t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.OPTION', {
      name: audience.name,
      count: audience.contacts_count,
    }),
  }))
);

const open = async () => {
  templateId.value = null;
  recurrenceRule.value = { ...props.campaign.recurrence_rule };
  resendAfterDays.value = props.campaign.resend_after_days;
  savedAudienceId.value =
    (props.campaign.audience || []).find(entry => entry.type === 'Audience')
      ?.id ?? null;
  dialogRef.value.open();
  const { data } = await AudiencesAPI.list();
  savedAudiences.value = data.payload;
};

const templatePayload = () => {
  const template = selectedTemplate.value;
  if (!template) return {};
  const parser = templateParserRef.value;
  return {
    message: parser?.renderedTemplate || '',
    template_params: {
      name: template.name,
      namespace: template.namespace || '',
      category: template.category || 'UTILITY',
      language: template.language,
      processed_params: parser?.processedParams || {},
    },
  };
};

const save = async () => {
  isSaving.value = true;
  try {
    const { data } = await CampaignsAPI.update(props.campaign.id, {
      ...templatePayload(),
      audience: [{ type: 'Audience', id: savedAudienceId.value }],
      recurrence_rule: recurrenceRule.value,
      resend_after_days: Number(resendAfterDays.value) || 0,
    });
    emit('updated', data);
    dialogRef.value.close();
    useAlert(t('CAMPAIGN.WHATSAPP.RECURRENCE.EDIT.SUCCESS'));
  } catch {
    useAlert(t('CAMPAIGN.WHATSAPP.RECURRENCE.ERROR'));
  } finally {
    isSaving.value = false;
  }
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('CAMPAIGN.WHATSAPP.RECURRENCE.EDIT.TITLE')"
    :description="t('CAMPAIGN.WHATSAPP.RECURRENCE.EDIT.DESCRIPTION')"
    :confirm-button-label="t('CAMPAIGN.WHATSAPP.RECURRENCE.EDIT.SAVE')"
    :is-loading="isSaving"
    :disable-confirm-button="!savedAudienceId || isTemplateBlocked"
    width="2xl"
    overflow-y-auto
    @confirm="save"
  >
    <div class="flex flex-col gap-4">
      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.TEMPLATE.LABEL') }}
        </span>
        <ComboBox
          v-model="templateId"
          :options="templateOptions"
          :placeholder="
            t('CAMPAIGN.WHATSAPP.RECURRENCE.EDIT.KEEP_TEMPLATE', {
              name: campaign.template_params?.name,
            })
          "
        />
      </div>
      <TemplateQualityWarning
        v-if="selectedTemplate"
        :template="selectedTemplate"
        :blocked="isTemplateBlocked"
      />
      <WhatsAppTemplateParser
        v-if="selectedTemplate"
        ref="templateParserRef"
        :template="selectedTemplate"
      />
      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.LABEL') }}
        </span>
        <ComboBox v-model="savedAudienceId" :options="savedAudienceOptions" />
      </div>
      <CampaignRecurrenceSettings
        v-model:rule="recurrenceRule"
        v-model:resend-after-days="resendAfterDays"
        :first-send="firstSend"
      />
    </div>
  </Dialog>
</template>
