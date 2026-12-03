import { describe, it, expect, vi, afterEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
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

// jsdom has <dialog> but not its modal methods.
HTMLDialogElement.prototype.showModal = function showModal() {
  this.open = true;
};
HTMLDialogElement.prototype.close = function close() {
  this.open = false;
};

let wrapper;
// The ⓘ opens a modal dialog, rendered in <body>.
const open = async (props = {}) => {
  wrapper = mount(PersonaInfo, {
    props: { member: helena, team, ...props },
    attachTo: document.body,
  });
  await wrapper.find('button').trigger('click');
  await flushPromises();
};
const all = selector => [...document.body.querySelectorAll(selector)];
const texts = selector => all(selector).map(el => el.textContent.trim());
const isOpen = () => document.body.querySelector('dialog').open;
const click = async selector => {
  all(selector)[0].click();
  await flushPromises();
};

describe('PersonaInfo', () => {
  afterEach(() => wrapper.unmount());

  it('opens a modal with the summary and the six sections', async () => {
    await open({ chatEnabled: true });

    expect(isOpen()).toBe(true);
    expect(texts('[data-summary]')).toEqual([
      'VIRTUAL_CLINIC.CHAT.SUBTITLE.MANAGER',
    ]);
    expect(all('dialog section')).toHaveLength(6);
  });

  it('lists what she looks up from her real tools, once per label', async () => {
    await open({ chatEnabled: true });

    expect(texts('[data-access]')).toEqual([
      'resumo do período',
      'atendimento agora',
      'times',
    ]);
    expect(texts('[data-teammate]')).toEqual(['Clara', 'Luciano']);
  });

  it('drops a label when the tool leaves the persona', async () => {
    await open({ member: { ...helena, tools: ['atendimento_agora'] } });

    expect(texts('[data-access]')).toEqual(['atendimento agora']);
  });

  it('hands a sample question over and closes when the chat is on', async () => {
    await open({ chatEnabled: true });

    await click('button[data-question]');

    expect(wrapper.emitted('ask')).toEqual([['Qual nossa taxa de faltas?']]);
    expect(isOpen()).toBe(false);
  });

  it('opens the chat from the footer button', async () => {
    await open({ chatEnabled: true });

    expect(texts('[data-footer]')).toEqual(['VIRTUAL_CLINIC.ABOUT.FOOTER']);
    await click('[data-chat]');

    expect(wrapper.emitted('chat')).toHaveLength(1);
    expect(isOpen()).toBe(false);
  });

  it('closes on the X', async () => {
    await open();

    await click('[data-close]');

    expect(isOpen()).toBe(false);
  });

  it('shows the questions as text and says why when the chat is off', async () => {
    await open({ chatEnabled: false, chatMissing: 'openai_key' });

    expect(all('button[data-question]')).toHaveLength(0);
    expect(all('[data-chat]')).toHaveLength(0);
    expect(texts('p[data-question]')).toHaveLength(2);
    expect(texts('[data-footer]')).toEqual([
      'VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.OPENAI_KEY',
    ]);
  });

  it('tells agents only administrators and managers can chat', async () => {
    await open();

    expect(texts('[data-footer]')).toEqual([
      'VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.ROLE',
    ]);
  });
});
