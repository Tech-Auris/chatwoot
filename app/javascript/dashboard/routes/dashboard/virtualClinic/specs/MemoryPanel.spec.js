import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import MemoryPanel from '../components/team/MemoryPanel.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import { emitter } from 'shared/helpers/mitt';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, vars) => (vars ? `${key} ${JSON.stringify(vars)}` : key),
    d: () => '18/12',
  }),
}));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getMemories: vi.fn(),
    registerUpgradeInterest: vi.fn(() => Promise.resolve()),
  },
}));

const memory = (id, scope, agentKey, text) => ({
  id,
  scope,
  agent_key: agentKey,
  text,
  origin: 'conversation',
  updated_at: 1766000000,
});
const helena = { persona: 'manager', name: 'Helena' };
const mounted = [];
const mountPanel = (props = {}) => {
  const wrapper = mount(MemoryPanel, {
    props,
    global: {
      stubs: {
        Button: true,
        Icon: true,
        PlanLock: { template: '<div data-test="plan-lock" />' },
        AgentsHub: {
          props: ['initialTab'],
          template: '<div data-test="agents-hub" :data-tab="initialTab" />',
        },
      },
    },
  });
  mounted.push(wrapper);
  return wrapper;
};

describe('MemoryPanel', () => {
  beforeEach(() => vi.clearAllMocks());
  afterEach(() => mounted.splice(0).forEach(wrapper => wrapper.unmount()));

  it('shows the empty file when the AI remembers nothing yet', async () => {
    VirtualClinicAPI.getMemories.mockResolvedValue({ data: { memories: [] } });
    const wrapper = mountPanel({ member: helena });
    await flushPromises();

    expect(wrapper.text()).toContain('memoria-helena.md');
    expect(wrapper.find('[data-test="memory-empty"]').exists()).toBe(true);
  });

  it("shows what the open agent uses: the clinic's, yours and its own", async () => {
    VirtualClinicAPI.getMemories.mockResolvedValue({
      data: {
        memories: [
          memory(1, 'clinic', null, 'Confirmar consultas 1 dia antes.'),
          memory(2, 'user', null, 'Prefere resumos curtos.'),
          memory(3, 'clinic', 'manager', 'Caixa fecha às 18h.'),
          memory(4, 'clinic', 'secretary', 'Só da Clara.'),
        ],
      },
    });
    const wrapper = mountPanel({ member: helena });
    await flushPromises();

    const sections = wrapper.findAll('section');
    expect(sections[0].text()).toContain('Confirmar consultas');
    expect(sections[1].text()).toContain('Prefere resumos curtos.');
    expect(sections[2].text()).toContain('Caixa fecha às 18h.');
    expect(wrapper.text()).not.toContain('Só da Clara.');
  });

  it("shows only the clinic's memories outside an agent conversation", async () => {
    VirtualClinicAPI.getMemories.mockResolvedValue({
      data: {
        memories: [
          memory(1, 'clinic', null, 'Da clínica.'),
          memory(3, 'clinic', 'manager', 'Da Helena.'),
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    expect(wrapper.text()).toContain('memoria-clinica.md');
    expect(wrapper.text()).toContain('Da clínica.');
    expect(wrapper.text()).not.toContain('Da Helena.');
  });

  it('reloads when an answer is ready (the agent may have remembered something)', async () => {
    VirtualClinicAPI.getMemories.mockResolvedValue({ data: { memories: [] } });
    mountPanel({ member: helena });
    await flushPromises();

    emitter.emit('virtualClinicMessageUpdated', { status: 'done' });
    expect(VirtualClinicAPI.getMemories).toHaveBeenCalledTimes(2);
  });

  it('shows Editar with a padlock on Free and invites to the Padrão plan', async () => {
    VirtualClinicAPI.getMemories.mockResolvedValue({ data: { memories: [] } });
    const wrapper = mountPanel({ aiTeam: { locks: { memory_edit: true } } });
    await flushPromises();

    const edit = wrapper.find('[data-locked="true"]');
    expect(edit.exists()).toBe(true);
    await edit.trigger('click');
    expect(wrapper.find('[data-test="agents-hub"]').exists()).toBe(false);
    expect(wrapper.text()).toContain('VIRTUAL_CLINIC.TEAM.MEMORY.FREE_NOTE');
  });

  it('opens the memory tab right here on Editar, without going to the map', async () => {
    VirtualClinicAPI.getMemories.mockResolvedValue({ data: { memories: [] } });
    const wrapper = mountPanel({ aiTeam: { locks: {} } });
    await flushPromises();

    await wrapper.find('[data-locked="false"]').trigger('click');
    expect(
      wrapper.find('[data-test="agents-hub"]').attributes('data-tab')
    ).toBe('memory');
  });
});
