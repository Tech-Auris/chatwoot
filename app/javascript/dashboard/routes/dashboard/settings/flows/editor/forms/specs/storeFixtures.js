import { createStore } from 'vuex';
import { ATTRIBUTES } from './helpers';

// A store with every list the Início and Ações forms read (they reuse the Automations' editors).
const getter = value => () => value;
const module = getters => ({
  namespaced: true,
  getters,
  actions: { get: vi.fn() },
});

export const INBOXES = [
  { id: 7, name: 'Comercial', channel_type: 'Channel::Whatsapp' },
];

export const buildFlowStore = ({ disabledFeatures = [] } = {}) =>
  createStore({
    modules: {
      accounts: {
        namespaced: true,
        getters: {
          getAccount: () => id => ({ id, features: {} }),
          isFeatureEnabledonAccount: () => (_id, feature) =>
            !disabledFeatures.includes(feature),
        },
      },
      attributes: module({
        getAttributes: getter(ATTRIBUTES),
        getAttributesByModel: () => model =>
          ATTRIBUTES.filter(attribute => attribute.attribute_model === model),
      }),
      labels: module({ getLabels: getter([{ id: 1, title: 'vip' }]) }),
      // From the module's state, as in the app: the records come back reactive.
      inboxes: {
        ...module({
          getInboxes: state => state.records,
          getWhatsAppTemplates: () => () => [],
        }),
        state: () => ({ records: structuredClone(INBOXES) }),
      },
      funnelStages: module({
        getFunnelStages: getter([
          { id: 1, name: 'Agendado', color: '#000' },
          { id: 2, name: 'Perdido', color: '#f00', requires_loss_reason: true },
        ]),
        getUIFlags: getter({ isFetched: true }),
      }),
      pipelines: module({
        getPipelines: getter([
          {
            id: 9,
            name: 'Comercial',
            stages: [{ id: 31, name: 'Lead', color: '#00f', kind: 'open' }],
          },
        ]),
      }),
      lossReasons: module({
        getLossReasons: getter([{ id: 3, name: 'Preço' }]),
      }),
      conversionEvents: module({ getConversionEvents: getter([]) }),
      teams: module({ getTeams: getter([{ id: 4, name: 'Recepção' }]) }),
      agents: module({
        getVerifiedNonInternalAgents: getter([{ id: 5, name: 'Ana' }]),
      }),
      campaigns: module({ getAllCampaigns: getter([]) }),
      contacts: module({ getContacts: getter([]) }),
      sla: module({ getSLA: getter([]) }),
      flows: module({
        getActiveFlows: getter([{ id: 12, name: 'Pós-consulta' }]),
      }),
    },
  });
