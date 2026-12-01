import { describe, it, expect, vi } from 'vitest';
import { mount } from '@vue/test-utils';
import PersonaInfo from '../components/PersonaInfo.vue';

const messages = {
  'VIRTUAL_CLINIC.TOOLS.ATENDIMENTO_AGORA': 'atendimento agora',
  'VIRTUAL_CLINIC.TOOLS.REPORTS_V2_TEAMS': 'times',
  'VIRTUAL_CLINIC.TOOLS.TEAMS_LIST': 'times',
  'VIRTUAL_CLINIC.TOOLS.RESUMO_PERIODO': 'resumo do período',
};
const lists = {
  'VIRTUAL_CLINIC.ABOUT.MANAGER.NO_ACCESS': ['dados financeiros'],
  'VIRTUAL_CLINIC.ABOUT.MANAGER.QUESTIONS': [
    'Qual nossa taxa de faltas?',
    'Qual o horário de pico da clínica?',
  ],
};
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) =>
      messages[key] || (params ? `${key} ${JSON.stringify(params)}` : key),
    te: key => key in messages,
    tm: key => lists[key],
    rt: item => item,
  }),
}));

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ({ value: false }),
}));

const team = [
  { persona: 'secretary', name: 'Clara' },
  { persona: 'manager', name: 'Helena' },
  { persona: 'marketing', name: 'Luciano' },
];
const helena = {
  persona: 'manager',
  name: 'Helena',
  tools: [
    'resumo_periodo',
    'atendimento_agora',
    'reports_v2_teams',
    'teams_list',
  ],
  delegates_to: ['secretary', 'marketing'],
};

// The popover opens on click and renders its content in <body>.
const open = async (props = {}) => {
  const wrapper = mount(PersonaInfo, {
    props: { member: helena, team, ...props },
    attachTo: document.body,
  });
  await wrapper.find('button').trigger('click');
  return wrapper;
};
const all = selector => [...document.body.querySelectorAll(selector)];
const texts = selector => all(selector).map(el => el.textContent.trim());

describe('PersonaInfo', () => {
  it('lists what she looks up from her real tools, once per label', async () => {
    const wrapper = await open({ chatEnabled: true });

    expect(texts('[data-access]')).toEqual([
      'resumo do período',
      'atendimento agora',
      'times',
    ]);
    expect(document.body.textContent).toContain('"names":"Clara, Luciano"');
    wrapper.unmount();
  });

  it('drops a label when the tool leaves the persona', async () => {
    const wrapper = await open({
      member: { ...helena, tools: ['atendimento_agora'] },
    });

    expect(texts('[data-access]')).toEqual(['atendimento agora']);
    wrapper.unmount();
  });

  it('sends a sample question when the chat is on', async () => {
    const wrapper = await open({ chatEnabled: true });

    all('button[data-question]')[0].click();

    expect(wrapper.emitted('ask')).toEqual([['Qual nossa taxa de faltas?']]);
    expect(texts('[data-footer]')).toEqual(['VIRTUAL_CLINIC.ABOUT.FOOTER']);
    wrapper.unmount();
  });

  it('shows the questions as text and says why when the chat is off', async () => {
    const wrapper = await open({
      chatEnabled: false,
      chatMissing: 'openai_key',
    });

    expect(all('button[data-question]')).toHaveLength(0);
    expect(texts('p[data-question]')).toHaveLength(2);
    expect(texts('[data-footer]')).toEqual([
      'VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.OPENAI_KEY',
    ]);
    wrapper.unmount();
  });

  it('tells agents only administrators and managers can chat', async () => {
    const wrapper = await open();

    expect(texts('[data-footer]')).toEqual([
      'VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.ROLE',
    ]);
    wrapper.unmount();
  });
});
