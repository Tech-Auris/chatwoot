import { createStore } from 'vuex';

export const ATTRIBUTES = [
  {
    attribute_model: 'contact_attribute',
    attribute_key: 'convenio',
    attribute_display_name: 'Convênio',
    attribute_display_type: 'text',
  },
  {
    attribute_model: 'conversation_attribute',
    attribute_key: 'procedimento',
    attribute_display_name: 'Procedimento',
    attribute_display_type: 'list',
    attribute_values: ['Botox', 'Limpeza'],
  },
];

export const buildStore = ({ attributes = ATTRIBUTES, variables = [] } = {}) =>
  createStore({
    modules: {
      attributes: {
        namespaced: true,
        getters: { getAttributes: () => attributes },
      },
      flows: {
        namespaced: true,
        getters: { getVariables: () => variables },
      },
    },
  });

export const lastEmitted = wrapper => {
  const events = wrapper.emitted('update:modelValue') || [];
  return events[events.length - 1]?.[0];
};
