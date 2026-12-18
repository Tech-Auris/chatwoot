import { describe, it, expect, vi } from 'vitest';
import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import TagAgents from '../TagAgents.vue';
import { useStoreGetters, useMapGetter } from 'dashboard/composables/store';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/store');
vi.mock('dashboard/composables/useKeyboardNavigableList', () => ({
  useKeyboardNavigableList: vi.fn(),
}));

const mountTags = props => {
  useStoreGetters.mockReturnValue({
    'agents/getVerifiedAgents': ref([
      { id: 1, name: 'Ana Teste', email: 'ana@example.com' },
    ]),
  });
  useMapGetter.mockReturnValue(ref([]));
  return mount(TagAgents, { props, global: { stubs: { Avatar: true } } });
};

describe('TagAgents', () => {
  it('offers the AI agents of the channel as mentions of type agent', async () => {
    const wrapper = mountTags({
      aiAgents: [{ agent_key: 'manager', name: 'Helena', title: 'Gerente' }],
    });

    expect(wrapper.text()).toContain('CONVERSATION.MENTION.AI_AGENTS');
    const options = wrapper.findAll('[role="option"]');
    expect(options[0].text()).toContain('Helena');

    await options[0].trigger('click');
    expect(wrapper.emitted('selectAgent')[0][0]).toMatchObject({
      type: 'agent',
      id: 'manager',
      name: 'Helena',
    });
  });

  it('shows no AI section without AI agents', () => {
    const wrapper = mountTags({});

    expect(wrapper.text()).not.toContain('CONVERSATION.MENTION.AI_AGENTS');
    expect(wrapper.text()).toContain('Ana Teste');
  });
});
