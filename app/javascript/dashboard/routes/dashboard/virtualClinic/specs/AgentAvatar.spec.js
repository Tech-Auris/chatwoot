import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount } from '@vue/test-utils';
import AgentAvatar from '../components/team/AgentAvatar.vue';

const face = vi.fn();
vi.mock('../composables/useAvatarArt', () => ({
  useAvatarArt: () => ({ face }),
}));

describe('AgentAvatar', () => {
  beforeEach(() => vi.clearAllMocks());

  it('shows the face of the default character of the map', () => {
    face.mockReturnValue('data:image/png;base64,clara');
    const wrapper = mount(AgentAvatar, {
      props: { member: { persona: 'secretary', name: 'Clara' } },
    });

    expect(face).toHaveBeenCalledWith({
      sheet: '7_personagens/clara_secretaria_spritesheet.png',
    });
    expect(wrapper.find('img').attributes('src')).toContain('clara');
  });

  it('uses the look the clinic picked in the editor', () => {
    face.mockReturnValue('data:x');
    const avatar = { sheet: '8_pessoas/pessoa_03.png' };
    mount(AgentAvatar, {
      props: { member: { persona: 'manager', name: 'Helena', avatar } },
    });

    expect(face).toHaveBeenCalledWith(avatar);
  });

  it('shows the initial while the art loads or is not available', () => {
    face.mockReturnValue('');
    const wrapper = mount(AgentAvatar, {
      props: { member: { persona: 'marketing', name: 'Luciano' } },
    });

    expect(wrapper.find('img').exists()).toBe(false);
    expect(wrapper.text()).toBe('L');
  });
});
