<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { vOnClickOutside } from '@vueuse/components';
import { useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import { answerNodes } from './validators';

// "Inserir variável": lists the Liquid variables the backend resolves (see the
// contract) plus the account's custom attributes, and emits the token picked.
const props = defineProps({
  flow: { type: Object, default: null },
  node: { type: Object, default: null },
  // `{{flow.answers.<node_id>}}` only resolves in webhook bodies.
  includeFlowAnswers: { type: Boolean, default: false },
});

const emit = defineEmits(['insert']);

const { t } = useI18n();
const attributes = useMapGetter('attributes/getAttributes');
const isOpen = ref(false);

const CONTACT_VARIABLES = [
  ['contact.name', 'CONTACT_NAME'],
  ['contact.first_name', 'CONTACT_FIRST_NAME'],
  ['contact.phone_number', 'CONTACT_PHONE'],
  ['contact.email', 'CONTACT_EMAIL'],
];
const OTHER_VARIABLES = [
  ['inbox.name', 'INBOX_NAME'],
  ['account.name', 'ACCOUNT_NAME'],
];
const APPOINTMENT_VARIABLES = [
  ['appointment.date', 'APPOINTMENT_DATE'],
  ['appointment.time', 'APPOINTMENT_TIME'],
  ['appointment.professional_name', 'APPOINTMENT_PROFESSIONAL'],
  ['appointment.procedure_name', 'APPOINTMENT_PROCEDURE'],
];

const token = key => `{{${key}}}`;

const fixedItems = list =>
  list.map(([key, label]) => ({
    label: t(`FLOW_BLOCKS.VARIABLES.${label}`),
    value: token(key),
    action: 'insert',
  }));

const attributeItems = (model, prefix) =>
  (attributes.value || [])
    .filter(attribute => attribute.attribute_model === model)
    .map(attribute => ({
      label: attribute.attribute_display_name,
      value: token(`${prefix}.custom_attribute.${attribute.attribute_key}`),
      action: 'insert',
    }));

const menuSections = computed(() => {
  const sections = [
    {
      title: t('FLOW_BLOCKS.VARIABLES.SECTIONS.CONTACT'),
      items: fixedItems(CONTACT_VARIABLES),
    },
    {
      title: t('FLOW_BLOCKS.VARIABLES.SECTIONS.CONTACT_ATTRIBUTES'),
      items: attributeItems('contact_attribute', 'contact'),
    },
    {
      title: t('FLOW_BLOCKS.VARIABLES.SECTIONS.CONVERSATION_ATTRIBUTES'),
      items: attributeItems('conversation_attribute', 'conversation'),
    },
    {
      title: t('FLOW_BLOCKS.VARIABLES.SECTIONS.OTHER'),
      items: fixedItems(OTHER_VARIABLES),
    },
    {
      title: t('FLOW_BLOCKS.VARIABLES.SECTIONS.APPOINTMENT'),
      items: fixedItems(APPOINTMENT_VARIABLES),
    },
  ];
  // A webhook start carries its own `data`; the key is the sender's, so the token is a template.
  if (props.flow?.trigger?.type === 'webhook') {
    sections.push({
      title: t('FLOW_BLOCKS.VARIABLES.SECTIONS.WEBHOOK'),
      items: [
        {
          label: t('FLOW_BLOCKS.VARIABLES.WEBHOOK_DATA'),
          value: token('trigger.data.campo'),
          action: 'insert',
        },
      ],
    });
  }
  if (props.includeFlowAnswers) {
    sections.push({
      title: t('FLOW_BLOCKS.VARIABLES.SECTIONS.ANSWERS'),
      items: answerNodes(props.flow, props.node?.id).map(answerNode => ({
        label: answerNode.data?.name || answerNode.id,
        value: token(`flow.answers.${answerNode.id}`),
        action: 'insert',
      })),
    });
  }
  return sections.filter(section => section.items.length);
});

const onAction = ({ value }) => {
  emit('insert', value);
  isOpen.value = false;
};
</script>

<template>
  <div v-on-click-outside="() => (isOpen = false)" class="relative">
    <Button
      type="button"
      size="xs"
      variant="ghost"
      color="slate"
      icon="i-lucide-braces"
      :label="t('FLOW_BLOCKS.VARIABLES.INSERT')"
      data-test="variable-inserter-toggle"
      @click="isOpen = !isOpen"
    />
    <DropdownMenu
      v-if="isOpen"
      :menu-sections="menuSections"
      show-search
      :search-placeholder="t('FLOW_BLOCKS.VARIABLES.SEARCH')"
      class="top-full mt-1 ltr:right-0 rtl:left-0 w-72 max-h-80"
      @action="onAction"
    />
  </div>
</template>
