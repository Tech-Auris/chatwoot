<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Select from 'dashboard/components-next/select/Select.vue';

// Where a value is saved: the contact's name or e-mail, or a custom attribute
// of the contact or of the conversation. Model: `{ type, key }` or null.
const props = defineProps({
  types: {
    type: Array,
    default: () => ['contact_attribute', 'conversation_attribute'],
  },
  allowNone: { type: Boolean, default: false },
  placeholder: { type: String, default: '' },
  error: { type: String, default: '' },
});

const target = defineModel({ type: Object, default: null });

const { t } = useI18n();
const attributes = useMapGetter('attributes/getAttributes');

const NONE = '__none__';
const encode = value => (value?.type ? `${value.type}:${value.key || ''}` : '');

const attributeOptions = (model, type) =>
  (attributes.value || [])
    .filter(attribute => attribute.attribute_model === model)
    .map(attribute => ({
      value: `${type}:${attribute.attribute_key}`,
      label: attribute.attribute_display_name,
    }));

const groups = computed(() => {
  const contactOptions = [];
  if (props.types.includes('contact_name'))
    contactOptions.push({
      value: 'contact_name:',
      label: t('FLOW_BLOCKS.TARGET.CONTACT_NAME'),
    });
  if (props.types.includes('contact_email'))
    contactOptions.push({
      value: 'contact_email:',
      label: t('FLOW_BLOCKS.TARGET.CONTACT_EMAIL'),
    });
  if (props.types.includes('contact_attribute'))
    contactOptions.push(
      ...attributeOptions('contact_attribute', 'contact_attribute')
    );

  const list = [];
  if (props.allowNone)
    list.push({
      label: t('FLOW_BLOCKS.TARGET.NONE_GROUP'),
      options: [{ value: NONE, label: t('FLOW_BLOCKS.TARGET.NONE') }],
    });
  if (contactOptions.length)
    list.push({
      label: t('FLOW_BLOCKS.TARGET.CONTACT_GROUP'),
      options: contactOptions,
    });
  if (props.types.includes('conversation_attribute')) {
    const conversationOptions = attributeOptions(
      'conversation_attribute',
      'conversation_attribute'
    );
    if (conversationOptions.length)
      list.push({
        label: t('FLOW_BLOCKS.TARGET.CONVERSATION_GROUP'),
        options: conversationOptions,
      });
  }
  return list;
});

const selectValue = computed({
  get: () => {
    if (!target.value?.type) return props.allowNone ? NONE : '';
    return encode(target.value);
  },
  set: value => {
    if (!value || value === NONE) {
      target.value = null;
      return;
    }
    const [type, ...rest] = value.split(':');
    const key = rest.join(':');
    target.value = { type, key: key || null };
  },
});
</script>

<template>
  <Select
    v-model="selectValue"
    :groups="groups"
    :placeholder="placeholder || t('FLOW_BLOCKS.TARGET.PLACEHOLDER')"
    :error="error"
    class="!w-full [&>select]:w-full"
  />
</template>
