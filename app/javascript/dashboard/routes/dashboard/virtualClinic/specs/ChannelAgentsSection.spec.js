import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import ChannelAgentsSection from '../components/team/ChannelAgentsSection.vue';
import InternalChatChannelsAPI from 'dashboard/api/internalChatChannels';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('../composables/useAvatarArt', () => ({
  useAvatarArt: () => ({ face: () => '' }),
}));
vi.mock('dashboard/api/internalChatChannels', () => ({
  default: {
    getAgents: vi.fn(),
    addAgent: vi.fn(() => Promise.resolve()),
    removeAgent: vi.fn(() => Promise.resolve()),
  },
}));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: { registerUpgradeInterest: vi.fn(() => Promise.resolve()) },
}));

const helena = {
  agent_key: 'manager',
  name: 'Helena',
  title: 'Gerente',
  is_ai: true,
};
const team = [
  { persona: 'secretary', name: 'Clara' },
  { persona: 'manager', name: 'Helena' },
];
let channelId = 1;
const mountSection = props =>
  mount(ChannelAgentsSection, {
    props: { channel: { id: channelId }, team, ...props },
    global: {
      stubs: { PlanLock: { template: '<div data-test="plan-lock" />' } },
    },
  });

describe('ChannelAgentsSection', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    channelId += 1;
    InternalChatChannelsAPI.getAgents.mockResolvedValue({ data: [helena] });
  });

  it('shows the AI agents of the channel, with the AI badge, to every member', async () => {
    const wrapper = mountSection({ canManage: false });
    await flushPromises();

    expect(wrapper.findAll('[data-test="channel-agent"]')).toHaveLength(1);
    expect(wrapper.text()).toContain('Helena');
    expect(wrapper.text()).toContain('INTERNAL_CHAT.AI_AGENTS.AI_BADGE');
    expect(wrapper.find('[data-test="add-agent"]').exists()).toBe(false);
    expect(wrapper.find('[data-test="remove-agent"]').exists()).toBe(false);
  });

  it('lets an admin add a teammate that is not in the channel yet', async () => {
    const wrapper = mountSection({ canManage: true });
    await flushPromises();

    const available = wrapper.findAll('[data-test="available-agent"]');
    expect(available).toHaveLength(1);
    expect(available[0].text()).toContain('Clara');

    await wrapper.find('[data-test="add-agent"]').trigger('click');
    await flushPromises();

    expect(InternalChatChannelsAPI.addAgent).toHaveBeenCalledWith(
      channelId,
      'secretary'
    );
  });

  it('shows a padlock on Free and never adds', async () => {
    const wrapper = mountSection({ canManage: true, locked: true });
    await flushPromises();

    const add = wrapper.find('[data-test="add-agent"]');
    expect(add.attributes('data-locked')).toBe('true');
    await add.trigger('click');
    await flushPromises();

    expect(InternalChatChannelsAPI.addAgent).not.toHaveBeenCalled();
    expect(wrapper.find('[data-test="plan-lock"]').exists()).toBe(true);
  });
});
