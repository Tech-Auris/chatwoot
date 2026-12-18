import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import { defineComponent, h } from 'vue';
import MemoryTab from '../components/hub/MemoryTab.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getMemories: vi.fn(),
    saveMemory: vi.fn(() => Promise.resolve({ data: {} })),
    deleteMemory: vi.fn(() => Promise.resolve()),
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

const mountTab = locks =>
  mount(MemoryTab, {
    props: { locks },
    global: { stubs: { Dialog: DialogStub } },
  });

describe('MemoryTab', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VirtualClinicAPI.getMemories.mockResolvedValue({
      data: {
        memories: [
          {
            id: 7,
            text: 'Abrimos aos sábados.',
            scope: 'clinic',
            origin: 'conversation',
          },
        ],
        limit: 200,
        count: 1,
      },
    });
  });

  it('opens on Free with edit and delete padlocked', async () => {
    const wrapper = mountTab({ memory_edit: true });
    await flushPromises();

    expect(wrapper.find('[data-memory]').text()).toContain(
      'Abrimos aos sábados.'
    );
    await wrapper.find('[data-delete]').trigger('click');

    expect(VirtualClinicAPI.deleteMemory).not.toHaveBeenCalled();
    expect(wrapper.find('[data-dialog]').exists()).toBe(true);
  });

  it('deletes on Padrão', async () => {
    const wrapper = mountTab({ memory_edit: false });
    await flushPromises();

    await wrapper.find('[data-delete]').trigger('click');
    await flushPromises();

    expect(VirtualClinicAPI.deleteMemory).toHaveBeenCalledWith(7);
  });

  it('shows the history search with a padlock on Free only', async () => {
    const free = mountTab({ memory_edit: true, history_search: true });
    const standard = mountTab({ memory_edit: false, history_search: false });
    await flushPromises();

    expect(
      free.find('[data-history-search] [data-locked="true"]').exists()
    ).toBe(true);
    expect(standard.find('[data-history-search] [data-locked]').exists()).toBe(
      false
    );
  });
});
