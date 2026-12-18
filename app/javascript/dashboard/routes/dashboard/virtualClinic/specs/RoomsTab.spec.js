import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import RoomsTab from '../components/hub/RoomsTab.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import { emitter } from 'shared/helpers/mitt';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('shared/composables/useMessageFormatter', () => ({
  useMessageFormatter: () => ({ formatMessage: text => text }),
}));
vi.mock('dashboard/api/agents', () => ({
  default: {
    get: vi.fn(() => Promise.resolve({ data: [{ id: 2, name: 'Ana' }] })),
  },
}));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getRooms: vi.fn(),
    getRoom: vi.fn(),
    createRoom: vi.fn(() => Promise.resolve({ data: {} })),
    deleteRoom: vi.fn(() => Promise.resolve()),
    postRoomMessage: vi.fn(() => Promise.resolve({ data: {} })),
    registerUpgradeInterest: vi.fn(() => Promise.resolve()),
  },
}));

const room = {
  id: 4,
  name: 'Recepção',
  people: [{ id: 1, name: 'Fábio' }],
  agents: ['manager'],
};
const aiTeam = {
  manages_team: true,
  members: [{ persona: 'manager', name: 'Helena' }],
};
const mountTab = (props = {}) =>
  mount(RoomsTab, {
    props: { aiTeam, locks: { rooms: false }, ...props },
    global: {
      directives: {
        dompurifyHtml: (el, binding) => {
          el.innerHTML = binding.value;
        },
      },
    },
  });

describe('RoomsTab', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VirtualClinicAPI.getRooms.mockResolvedValue({ data: { rooms: [room] } });
    VirtualClinicAPI.getRoom.mockResolvedValue({
      data: {
        ...room,
        messages: [
          {
            id: 1,
            role: 'user',
            status: 'done',
            content: 'Bom dia',
            author: 'Fábio',
            room_id: 4,
          },
        ],
      },
    });
  });

  it('lists the rooms of the person with who is in them', async () => {
    const wrapper = mountTab();
    await flushPromises();

    expect(wrapper.find('[data-room-item]').text()).toContain('Fábio, Helena');
  });

  it('opens a room, sends a message and shows the answers live', async () => {
    const wrapper = mountTab();
    await flushPromises();
    await wrapper.find('[data-room-item]').trigger('click');
    await flushPromises();

    await wrapper.find('[data-room-draft]').setValue('@Helena quantos leads?');
    await wrapper.find('[data-room-send]').trigger('click');
    expect(VirtualClinicAPI.postRoomMessage).toHaveBeenCalledWith(
      4,
      '@Helena quantos leads?'
    );

    emitter.emit('virtualClinicRoomMessage', {
      id: 2,
      role: 'assistant',
      status: 'done',
      content: '12 leads',
      persona: 'manager',
      room_id: 4,
    });
    emitter.emit('virtualClinicRoomMessage', {
      id: 3,
      role: 'user',
      status: 'done',
      content: 'outra sala',
      room_id: 99,
    });
    await flushPromises();

    const shown = wrapper
      .findAll('[data-room-message]')
      .map(item => item.text());
    expect(shown).toHaveLength(2);
    expect(shown[1]).toContain('Helena');
    expect(shown[1]).toContain('12 leads');
  });

  it('lets only managers create rooms', async () => {
    const wrapper = mountTab({ aiTeam: { ...aiTeam, manages_team: false } });
    await flushPromises();

    expect(wrapper.find('[data-new-room]').exists()).toBe(false);
  });

  it('shows the padlock on Free without calling the API', async () => {
    const wrapper = mountTab({ locks: { rooms: true } });
    await flushPromises();

    expect(VirtualClinicAPI.getRooms).not.toHaveBeenCalled();
    expect(wrapper.find('[data-locked="true"]').exists()).toBe(true);
  });
});
