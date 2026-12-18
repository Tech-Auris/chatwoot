import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import TasksTab from '../components/hub/TasksTab.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import { emitter } from 'shared/helpers/mitt';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getRuns: vi.fn(),
    stopRun: vi.fn(() =>
      Promise.resolve({ data: { id: 1, status: 'cancelled' } })
    ),
    registerUpgradeInterest: vi.fn(() => Promise.resolve()),
  },
}));

const task = {
  id: 1,
  kind: 'task',
  agent_key: 'manager',
  status: 'running',
  prompt: 'Analise as faltas do trimestre',
  started_at: 1797600000,
};

const mountTab = (locks = { tasks: false }) =>
  mount(TasksTab, {
    props: {
      aiTeam: { members: [{ persona: 'manager', name: 'Helena' }] },
      locks,
    },
    global: { stubs: { Dialog: true } },
  });

describe('TasksTab', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VirtualClinicAPI.getRuns.mockResolvedValue({
      data: { runs: [{ ...task }] },
    });
  });

  it('lists the tasks of the person with their status', async () => {
    const wrapper = mountTab();
    await flushPromises();

    expect(VirtualClinicAPI.getRuns).toHaveBeenCalledWith({ kind: 'task' });
    expect(wrapper.find('[data-task]').text()).toContain('Helena');
    expect(wrapper.find('[data-status]').text()).toBe(
      'VIRTUAL_CLINIC.HUB.RUNS.STATUS.RUNNING'
    );
  });

  it('stops a running task', async () => {
    const wrapper = mountTab();
    await flushPromises();

    await wrapper.find('[data-stop-task]').trigger('click');
    await flushPromises();

    expect(VirtualClinicAPI.stopRun).toHaveBeenCalledWith(1);
    expect(wrapper.find('[data-status]').text()).toBe(
      'VIRTUAL_CLINIC.HUB.RUNS.STATUS.CANCELLED'
    );
  });

  it('updates the status when the task ends', async () => {
    const wrapper = mountTab();
    await flushPromises();

    emitter.emit('virtualClinicRunUpdated', {
      ...task,
      status: 'done',
      result: 'Pronto.',
    });
    await flushPromises();

    expect(wrapper.find('[data-status]').text()).toBe(
      'VIRTUAL_CLINIC.HUB.RUNS.STATUS.DONE'
    );
    expect(wrapper.text()).toContain('Pronto.');
  });

  it('shows the padlock on Free', async () => {
    VirtualClinicAPI.getRuns.mockResolvedValue({ data: { runs: [] } });
    const wrapper = mountTab({ tasks: true });
    await flushPromises();

    expect(wrapper.find('[data-locked="true"]').exists()).toBe(true);
  });
});
