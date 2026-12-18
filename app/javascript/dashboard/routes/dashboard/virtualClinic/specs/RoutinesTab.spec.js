import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import { defineComponent, h } from 'vue';
import RoutinesTab from '../components/hub/RoutinesTab.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getRoutines: vi.fn(),
    getRuns: vi.fn(() => Promise.resolve({ data: { runs: [] } })),
    setRoutineStatus: vi.fn(() => Promise.resolve({ data: {} })),
    deleteRoutine: vi.fn(() => Promise.resolve()),
    stopRun: vi.fn(() =>
      Promise.resolve({ data: { id: 8, status: 'cancelled' } })
    ),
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

const routine = {
  id: 3,
  agent_key: 'manager',
  prompt: 'Resumo das faltas',
  description: 'Todo dia às 08:00',
  status: 'active',
  next_run_at: 1797600000,
  cost_usd: 0.0123,
  runs_count: 2,
  silent: false,
};

const mountTab = locks =>
  mount(RoutinesTab, {
    props: {
      aiTeam: { members: [{ persona: 'manager', name: 'Helena' }] },
      locks,
    },
    global: { stubs: { Dialog: DialogStub } },
  });

describe('RoutinesTab', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VirtualClinicAPI.getRoutines.mockResolvedValue({
      data: { routines: [routine], limit: 20 },
    });
  });

  it('lists the routine with who does it, when and what it cost', async () => {
    const wrapper = mountTab({ routines: false });
    await flushPromises();

    const text = wrapper.find('[data-routine]').text();
    expect(text).toContain('Helena · Todo dia às 08:00');
    expect(text).toContain('Resumo das faltas');
    expect(text).toContain('VIRTUAL_CLINIC.HUB.ROUTINES.COST');
  });

  it('pauses a routine', async () => {
    const wrapper = mountTab({ routines: false });
    await flushPromises();

    await wrapper.find('[data-pause]').trigger('click');

    expect(VirtualClinicAPI.setRoutineStatus).toHaveBeenCalledWith(3, 'paused');
  });

  it('shows the padlock on Free', async () => {
    VirtualClinicAPI.getRoutines.mockResolvedValue({
      data: { routines: [], limit: 20 },
    });
    const wrapper = mountTab({ routines: true });
    await flushPromises();

    expect(wrapper.find('[data-locked="true"]').exists()).toBe(true);
    expect(wrapper.find('[data-empty]').exists()).toBe(true);
  });

  it('stops a run that is still running', async () => {
    VirtualClinicAPI.getRuns.mockResolvedValue({
      data: {
        runs: [
          { id: 8, status: 'running', started_at: 1797600000, cost_usd: null },
        ],
      },
    });
    const wrapper = mountTab({ routines: false });
    await flushPromises();
    await wrapper.find('[data-runs]').trigger('click');
    await flushPromises();

    await wrapper.find('[data-stop-run]').trigger('click');
    await flushPromises();

    expect(VirtualClinicAPI.stopRun).toHaveBeenCalledWith(8);
    expect(wrapper.find('[data-stop-run]').exists()).toBe(false);
  });

  it('shows the silent runs in the history too', async () => {
    VirtualClinicAPI.getRuns.mockResolvedValue({
      data: {
        runs: [
          {
            id: 9,
            status: 'no_update',
            started_at: 1797600000,
            cost_usd: 0.001,
          },
        ],
      },
    });
    const wrapper = mountTab({ routines: false });
    await flushPromises();
    await wrapper.find('[data-runs]').trigger('click');
    await flushPromises();

    expect(wrapper.find('[data-run]').text()).toContain(
      'VIRTUAL_CLINIC.HUB.RUNS.STATUS.NO_UPDATE'
    );
  });
});
