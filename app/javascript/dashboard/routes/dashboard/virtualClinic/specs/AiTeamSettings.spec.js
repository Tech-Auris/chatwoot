import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import { defineComponent, h } from 'vue';
import AiTeamSettings from '../components/AiTeamSettings.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const DialogStub = defineComponent({
  emits: ['close'],
  setup(_, { slots, emit, expose }) {
    expose({ open: () => {}, close: () => emit('close') });
    return () => h('div', slots.default?.());
  },
});

const roster = [
  { persona: 'secretary', name: 'Clara', enabled: true, can_disable: false },
  { persona: 'manager', name: 'Helena', enabled: true, can_disable: true },
  { persona: 'marketing', name: 'Luciano', enabled: false, can_disable: true },
];
const editor = { saveTeams: vi.fn(() => Promise.resolve()) };

const mountSettings = () =>
  mount(AiTeamSettings, {
    props: { roster, editor },
    global: { stubs: { Dialog: DialogStub } },
  });

const toggle = (wrapper, persona) =>
  wrapper.find(`[data-persona="${persona}"]`).trigger('click');

const confirm = async wrapper => {
  await wrapper.findComponent(DialogStub).vm.$emit('confirm');
  await flushPromises();
};

describe('AiTeamSettings', () => {
  beforeEach(() => vi.clearAllMocks());

  it('keeps Clara always on', () => {
    const wrapper = mountSettings();
    const clara = wrapper.find('[data-persona="secretary"]');

    expect(clara.attributes('disabled')).toBeDefined();
    expect(clara.attributes('aria-checked')).toBe('true');
  });

  it('saves only the teammates that changed', async () => {
    const wrapper = mountSettings();
    await toggle(wrapper, 'manager');
    await toggle(wrapper, 'marketing');
    await confirm(wrapper);

    expect(editor.saveTeams).toHaveBeenCalledWith({
      manager: { enabled: false },
      marketing: { enabled: undefined },
    });
    expect(wrapper.emitted('saved')).toHaveLength(1);
  });

  it('saves nothing when nothing changed', async () => {
    const wrapper = mountSettings();
    await confirm(wrapper);

    expect(editor.saveTeams).not.toHaveBeenCalled();
    expect(wrapper.emitted('close')).toHaveLength(1);
  });
});
