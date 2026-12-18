import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import { defineComponent, h } from 'vue';
import SkillsTab from '../components/hub/SkillsTab.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, te: () => false }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getSkills: vi.fn(),
    saveSkill: vi.fn(() => Promise.resolve({ data: {} })),
    deleteSkill: vi.fn(() => Promise.resolve()),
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

const data = {
  skills: [
    {
      id: 1,
      key: 'manager_padrao',
      name: 'Gestão da clínica',
      origin: 'auris',
      tool_keys: ['funil_resumo'],
      agent_keys: ['manager'],
      version: 1,
    },
  ],
  tools: [{ key: 'funil_resumo', write: false }],
  agents: [{ key: 'manager', name: 'Helena', origin: 'auris' }],
};

const mountTab = locks =>
  mount(SkillsTab, {
    props: { locks },
    global: { stubs: { Dialog: DialogStub } },
  });

describe('SkillsTab', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VirtualClinicAPI.getSkills.mockResolvedValue({ data });
  });

  it('shows the Auris skills read-only', async () => {
    const wrapper = mountTab({ clinic_skills: false });
    await flushPromises();

    const auris = wrapper.find('[data-origin="auris"]');
    expect(auris.text()).toContain('Gestão da clínica');
    expect(auris.findAll('button')).toHaveLength(0);
  });

  it('padlocks a new skill on Free and invites to the Padrão plan', async () => {
    const wrapper = mountTab({ clinic_skills: true });
    await flushPromises();

    const button = wrapper.find('[data-locked="true"]');
    expect(button.exists()).toBe(true);
    await button.trigger('click');

    expect(wrapper.find('form').exists()).toBe(false);
    expect(wrapper.find('[data-dialog]').exists()).toBe(true);
  });

  it('creates a clinic skill on Padrão', async () => {
    const wrapper = mountTab({ clinic_skills: false });
    await flushPromises();

    await wrapper.find('[data-locked="false"]').trigger('click');
    await wrapper.find('[data-field="name"]').setValue('Faltas');
    await wrapper.find('[data-field="instructions"]').setValue('Compare.');
    await wrapper.find('form').trigger('submit');
    await flushPromises();

    expect(VirtualClinicAPI.saveSkill).toHaveBeenCalledWith(
      expect.objectContaining({ name: 'Faltas', instructions: 'Compare.' })
    );
    expect(wrapper.emitted('changed')).toHaveLength(1);
  });

  it('shows why the server refused the skill', async () => {
    VirtualClinicAPI.saveSkill.mockRejectedValueOnce({
      response: { data: { message: 'Links e sites não são permitidos.' } },
    });
    const wrapper = mountTab({ clinic_skills: false });
    await flushPromises();

    await wrapper.find('[data-locked="false"]').trigger('click');
    await wrapper.find('[data-field="name"]').setValue('Link');
    await wrapper.find('form').trigger('submit');
    await flushPromises();

    expect(wrapper.find('[data-error]').text()).toBe(
      'Links e sites não são permitidos.'
    );
  });
});
