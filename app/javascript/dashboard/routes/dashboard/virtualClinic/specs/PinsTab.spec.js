import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import PinsTab from '../components/hub/PinsTab.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getPins: vi.fn(),
    getPinData: vi.fn(),
    unpin: vi.fn(() => Promise.resolve()),
    registerUpgradeInterest: vi.fn(() => Promise.resolve()),
  },
}));

const chart = {
  type: 'bar',
  title: 'Leads',
  labels: ['seg'],
  series: [{ name: 'Leads', data: [9] }],
};
const mountTab = locks =>
  mount(PinsTab, {
    props: {
      aiTeam: { members: [{ persona: 'manager', name: 'Helena' }] },
      locks,
    },
    global: {
      stubs: {
        ChatChart: {
          props: ['chart'],
          template: '<div data-chart>{{ chart.series[0].data }}</div>',
        },
      },
    },
  });

describe('PinsTab', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VirtualClinicAPI.getPins.mockResolvedValue({
      data: { pins: [{ id: 3, title: 'Leads', agent_key: 'manager' }] },
    });
  });

  it('asks each card its data again when it opens', async () => {
    VirtualClinicAPI.getPinData.mockResolvedValue({ data: { chart } });
    const wrapper = mountTab({ pin_chart: false });
    await flushPromises();

    expect(VirtualClinicAPI.getPinData).toHaveBeenCalledWith(3);
    expect(wrapper.find('[data-chart]').text()).toContain('9');
  });

  it('says when a card could not be updated, and unpins it', async () => {
    VirtualClinicAPI.getPinData.mockResolvedValue({
      data: { error: 'unavailable' },
    });
    const wrapper = mountTab({ pin_chart: false });
    await flushPromises();

    expect(wrapper.find('[data-pin-error]').exists()).toBe(true);
    await wrapper.find('[data-unpin]').trigger('click');
    await flushPromises();
    expect(VirtualClinicAPI.unpin).toHaveBeenCalledWith(3);
    expect(wrapper.find('[data-pin-card]').exists()).toBe(false);
  });

  it('shows the padlock on Free without calling the API', async () => {
    const wrapper = mountTab({ pin_chart: true });
    await flushPromises();

    expect(VirtualClinicAPI.getPins).not.toHaveBeenCalled();
    expect(wrapper.find('[data-locked="true"]').exists()).toBe(true);
  });
});
