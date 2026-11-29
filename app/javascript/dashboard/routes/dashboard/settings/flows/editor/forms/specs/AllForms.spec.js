import { mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { createStore } from 'vuex';
import StartForm from '../StartForm.vue';
import SettingsForm from '../SettingsForm.vue';
import MessageForm from '../MessageForm.vue';
import QuestionForm from '../QuestionForm.vue';
import MenuForm from '../MenuForm.vue';
import TemplateForm from '../TemplateForm.vue';
import ConditionForm from '../ConditionForm.vue';
import ScheduleForm from '../ScheduleForm.vue';
import WaitForm from '../WaitForm.vue';
import CrmActionForm from '../CrmActionForm.vue';
import WebhookForm from '../WebhookForm.vue';
import SecretaryForm from '../SecretaryForm.vue';
import TransferForm from '../TransferForm.vue';
import EndForm from '../EndForm.vue';
import { ATTRIBUTES, lastEmitted } from './helpers';

const TEMPLATE = {
  name: 'confirmacao_consulta',
  language: 'pt_BR',
  category: 'UTILITY',
  status: 'APPROVED',
  components: [
    { type: 'BODY', text: 'Olá {{1}}, confirma sua consulta em {{2}}?' },
    {
      type: 'BUTTONS',
      buttons: [
        { type: 'QUICK_REPLY', text: 'Confirmar' },
        { type: 'URL', text: 'Site', url: 'https://x.com' },
        { type: 'QUICK_REPLY', text: 'Remarcar' },
      ],
    },
  ],
};

const INBOXES = [
  {
    id: 7,
    name: 'Comercial',
    channel_type: 'Channel::Whatsapp',
    provider: 'whatsapp_cloud',
    message_templates: [
      TEMPLATE,
      { ...TEMPLATE, name: 'pendente', status: 'PENDING' },
    ],
  },
  { id: 8, name: 'QR code', channel_type: 'Channel::Whatsapp' },
];

const getter = value => () => value;
const module = getters => ({
  namespaced: true,
  getters,
  actions: { get: vi.fn() },
});

const buildStore = () =>
  createStore({
    modules: {
      attributes: module({ getAttributes: getter(ATTRIBUTES) }),
      labels: module({ getLabels: getter([{ id: 1, title: 'vip' }]) }),
      inboxes: module({
        getInboxes: getter(INBOXES),
        getWhatsAppTemplates: () => id =>
          INBOXES.find(inbox => inbox.id === Number(id))?.message_templates,
      }),
      funnelStages: module({
        getFunnelStages: getter([
          { id: 1, name: 'Agendado', color: '#000' },
          { id: 2, name: 'Perdido', color: '#f00', requires_loss_reason: true },
        ]),
      }),
      pipelines: module({ getPipelines: getter([]) }),
      lossReasons: module({
        getLossReasons: getter([{ id: 3, name: 'Preço' }]),
      }),
      conversionEvents: module({ getConversionEvents: getter([]) }),
      teams: module({ getTeams: getter([{ id: 4, name: 'Recepção' }]) }),
      agents: module({
        getVerifiedNonInternalAgents: getter([{ id: 5, name: 'Ana' }]),
      }),
    },
  });

const FLOW = {
  id: 1,
  system_key: null,
  draft_graph: {
    nodes: [
      {
        id: 'n_menu',
        type: 'menu',
        data: { name: 'Menu', options: [{ id: 'a', title: 'Agendar' }] },
      },
    ],
  },
};

const mountForm = (component, modelValue = {}, flow = FLOW) =>
  mount(component, {
    props: { modelValue, node: { id: 'n_self', type: 'x' }, flow },
    global: { plugins: [buildStore()] },
  });

describe('flow block forms', () => {
  it.each([
    StartForm,
    SettingsForm,
    MessageForm,
    QuestionForm,
    MenuForm,
    TemplateForm,
    ConditionForm,
    ScheduleForm,
    WaitForm,
    CrmActionForm,
    WebhookForm,
    SecretaryForm,
    TransferForm,
    EndForm,
  ])('renders %# with empty data and emits nothing', component => {
    const wrapper = mountForm(component);

    expect(wrapper.html()).toBeTruthy();
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  });

  it('notes on the system flow that clinic flows win over it', () => {
    const wrapper = mountForm(StartForm, {}, { ...FLOW, system_key: 'x' });

    expect(wrapper.text()).toContain('A clinic flow with the same trigger');
  });

  it('asks the Transfer block for a team or an agent', () => {
    expect(mountForm(TransferForm).text()).toContain(
      'Choose a team or an agent.'
    );
    expect(mountForm(TransferForm, { team_id: 4 }).text()).not.toContain(
      'Choose a team or an agent.'
    );
  });

  it('fills the Template block from an approved template', async () => {
    const wrapper = mountForm(TemplateForm, { inbox_id: 7 });

    wrapper.vm.$.setupState.templateId = 'confirmacao_consulta::pt_BR';
    await nextTick();

    expect(lastEmitted(wrapper)).toMatchObject({
      inbox_id: 7,
      template_name: 'confirmacao_consulta',
      language: 'pt_BR',
      category: 'UTILITY',
      body_text: 'Olá {{1}}, confirma sua consulta em {{2}}?',
      params: { 1: '', 2: '' },
      buttons: [
        { id: 'b1', title: 'Confirmar' },
        { id: 'b2', title: 'Remarcar' },
      ],
    });
  });

  it('offers only cloud inboxes and approved templates', () => {
    const wrapper = mountForm(TemplateForm, { inbox_id: 7 });
    const { inboxOptions, templateOptions } = wrapper.vm.$.setupState;

    expect(inboxOptions.map(option => option.id)).toEqual([7]);
    expect(templateOptions.map(option => option.id)).toEqual([
      'confirmacao_consulta::pt_BR',
    ]);
  });

  it('lists previous menus as answers in the Condition block', () => {
    const wrapper = mountForm(ConditionForm);
    const groups = wrapper.vm.$.setupState.attributeGroups;

    expect(groups.at(-1).options).toEqual([
      { value: 'answer::n_menu', label: 'Menu' },
    ]);
  });
});
