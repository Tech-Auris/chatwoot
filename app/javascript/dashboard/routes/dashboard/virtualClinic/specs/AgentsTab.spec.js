import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import { defineComponent, h } from 'vue';
import AgentsTab from '../components/hub/AgentsTab.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getAgents: vi.fn(),
    saveAgent: vi.fn(() => Promise.resolve({ data: {} })),
    deleteAgent: vi.fn(() => Promise.resolve()),
    registerUpgradeInterest: vi.fn(() => Promise.resolve()),
  },
}));

const DialogStub = defineComponent({
  emits: ['close'],
  setup(_, { slots, emit, expose }) {
    expose({ open: () => {}, close: () => emit('close') });
    return () => h('div', { 'data-dialog': true }, slots.default?.());
  },
});

const data = {
  agents: [
    {
      key: 'manager',
      name: 'Helena',
      role: 'gerente',
      scope: 'números',
      origin: 'auris',
      enabled: true,
      who_can_talk: [],
      skill_ids: [1],
    },
  ],
  templates: [
    {
      key: 'financeiro',
      name: 'Financeiro',
      role: 'financeiro',
      scope: 'valores',
      instructions: 'Fale de valores.',
      skills: ['manager_padrao'],
    },
  ],
  skills: [{ id: 1, key: 'manager_padrao', name: 'Gestão', origin: 'auris' }],
  roles: ['manager', 'agent'],
};

const mountTab = locks =>
  mount(AgentsTab, {
    props: { locks },
    global: { stubs: { Dialog: DialogStub } },
  });

describe('AgentsTab', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VirtualClinicAPI.getAgents.mockResolvedValue({ data });
  });

  it('shows Helena as set up by Auris, without editing', async () => {
    const wrapper = mountTab({ clinic_agents: false });
    await flushPromises();

    const helena = wrapper.find('[data-origin="auris"]');
    expect(helena.text()).toContain('Helena');
    expect(helena.findAll('button')).toHaveLength(0);
  });

  it('padlocks a new agent on Free', async () => {
    const wrapper = mountTab({ clinic_agents: true });
    await flushPromises();

    await wrapper.find('[data-locked="true"]').trigger('click');

    expect(wrapper.find('form').exists()).toBe(false);
    expect(wrapper.find('[data-dialog]').exists()).toBe(true);
  });

  it('creates an agent from a template on Padrão', async () => {
    const wrapper = mountTab({ clinic_agents: false });
    await flushPromises();

    await wrapper.find('[data-locked="false"]').trigger('click');
    await wrapper.find('[data-field="template"]').setValue('financeiro');
    await wrapper.find('form').trigger('submit');
    await flushPromises();

    expect(VirtualClinicAPI.saveAgent).toHaveBeenCalledWith(
      expect.objectContaining({
        name: 'Financeiro',
        role: 'financeiro',
        instructions: 'Fale de valores.',
        skill_ids: [1],
        who_can_talk: ['manager'],
      })
    );
    expect(wrapper.emitted('changed')).toHaveLength(1);
  });
});
