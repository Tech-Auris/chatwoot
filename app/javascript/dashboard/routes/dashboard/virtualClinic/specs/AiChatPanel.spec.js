import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import { emitter } from 'shared/helpers/mitt';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import AiChatPanel from '../components/AiChatPanel.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
    te: () => false,
  }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ name: 'internal_chat_ai', params: { accountId: '1' } }),
}));
vi.mock('../composables/useMemoryPanel', () => ({
  useMemoryPanel: () => ({ open: { value: true }, toggle: vi.fn() }),
}));
vi.mock('../composables/useAvatarArt', () => ({
  useAvatarArt: () => ({ face: () => '' }),
}));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getThread: vi.fn(),
    getActivity: vi.fn(() => Promise.resolve({ data: { runs: [] } })),
    sendMessage: vi.fn(),
    resetThread: vi.fn(),
    getAlerts: vi.fn(),
    acknowledgeAlerts: vi.fn(),
    createRoutine: vi.fn(() => Promise.resolve({ data: {} })),
    stopAnswer: vi.fn(() => Promise.resolve()),
    pinChart: vi.fn(() => Promise.resolve({ data: { id: 1 } })),
    getPendingActions: vi.fn(() =>
      Promise.resolve({
        data: {
          pending_actions: [
            {
              id: 77,
              status: 'pending',
              token: 't',
              params: {},
              fields: [],
              summary: 'Colocar a etiqueta "retorno"',
              target: 'Conversa #3 · Teste',
            },
          ],
        },
      })
    ),
  },
}));

const member = {
  persona: 'secretary',
  name: 'Clara',
  suggestions: ['Quem você está atendendo agora?'],
};

const mountPanel = (alertCount = 0, news = null, question = '') =>
  mount(AiChatPanel, {
    props: { member, alertCount, news, question },
    global: {
      stubs: {
        Button: true,
        Icon: true,
        ChatChart: true,
        HelenaNews: true,
        PersonaInfo: true,
      },
      directives: {
        dompurifyHtml: (el, binding) => {
          el.innerHTML = binding.value;
        },
      },
    },
  });

describe('AiChatPanel', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VirtualClinicAPI.getThread.mockResolvedValue({ data: { messages: [] } });
  });

  it('leaves the question picked in the ⓘ in the field, without sending', async () => {
    const wrapper = mountPanel(0, null, 'Quais follow-ups saem hoje?');
    await flushPromises();

    expect(VirtualClinicAPI.sendMessage).not.toHaveBeenCalled();
    expect(wrapper.find('textarea').element.value).toBe(
      'Quais follow-ups saem hoje?'
    );
    expect(wrapper.emitted('asked')).toHaveLength(1);
  });

  it('sends a suggestion, shows the AI thinking and renders the answer when it arrives', async () => {
    VirtualClinicAPI.sendMessage.mockResolvedValue({
      data: {
        messages: [
          {
            id: 1,
            role: 'user',
            status: 'done',
            content: 'Quem você está atendendo agora?',
          },
          { id: 2, role: 'assistant', status: 'pending', content: null },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    await wrapper.find('button.rounded-full').trigger('click');
    await flushPromises();

    expect(VirtualClinicAPI.sendMessage).toHaveBeenCalledWith(
      'secretary',
      'Quem você está atendendo agora?'
    );
    expect(wrapper.find('[data-thinking]').exists()).toBe(true);

    emitter.emit('virtualClinicMessageUpdated', {
      id: 2,
      role: 'assistant',
      status: 'done',
      content: 'Agora estou com **7 pacientes**.',
      tool_calls: [{ name: 'atendimento_agora', arguments: {} }],
    });
    await flushPromises();

    expect(wrapper.html()).toContain('<strong>7 pacientes</strong>');
    expect(wrapper.text()).toContain('atendimento_agora');
    expect(wrapper.find('[data-thinking]').exists()).toBe(false);
  });

  it('explains the daily limit set by the clinic', async () => {
    VirtualClinicAPI.sendMessage.mockRejectedValue({
      response: { status: 429 },
    });
    const wrapper = mountPanel();
    await flushPromises();

    await wrapper.find('button.rounded-full').trigger('click');
    await flushPromises();

    expect(wrapper.text()).toContain('VIRTUAL_CLINIC.CHAT.DAILY_LIMIT');
  });

  it('shows what Clara raised her hand for, with the patients, and marks it as seen', async () => {
    VirtualClinicAPI.getAlerts.mockResolvedValue({
      data: {
        alerts: [
          {
            id: 7,
            persona: 'secretary',
            message: '1 paciente está sem resposta há mais de 30 minutos.',
            payload: {
              patients: [
                { name: 'Maria', conversation_id: 42, waiting_minutes: 51 },
              ],
            },
          },
          { id: 8, persona: 'manager', message: 'Faltas', payload: {} },
        ],
      },
    });
    const wrapper = mountPanel(1);
    await flushPromises();

    expect(wrapper.text()).toContain('1 paciente está sem resposta');
    expect(wrapper.text()).toContain('"name":"Maria","id":42,"minutes":51');
    expect(wrapper.text()).not.toContain('Faltas');
    expect(VirtualClinicAPI.acknowledgeAlerts).toHaveBeenCalledWith(
      'secretary'
    );
  });

  it('keeps the earlier talk above the alert and the new talk below it', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          { id: 1, role: 'user', status: 'done', content: 'Pergunta antiga' },
        ],
      },
    });
    VirtualClinicAPI.getAlerts.mockResolvedValue({
      data: {
        alerts: [
          {
            id: 7,
            persona: 'secretary',
            message: '5 pacientes sem resposta',
            payload: {},
          },
        ],
      },
    });
    VirtualClinicAPI.sendMessage.mockResolvedValue({
      data: {
        messages: [
          { id: 2, role: 'user', status: 'done', content: 'Pergunta nova' },
          { id: 3, role: 'assistant', status: 'pending', content: null },
        ],
      },
    });
    const wrapper = mountPanel(1, { notifications: [], release: null });
    await flushPromises();

    await wrapper.find('button.rounded-full').trigger('click');
    await flushPromises();

    const html = wrapper.html();
    const order = [
      'Pergunta antiga',
      '5 pacientes sem resposta',
      'helena-news-stub',
      'Pergunta nova',
      'VIRTUAL_CLINIC.CHAT.THINKING',
    ].map(text => html.indexOf(text));
    expect(order.every(index => index > -1)).toBe(true);
    expect(order).toEqual([...order].sort((a, b) => a - b));
  });

  it('does not look for alerts when there are none', async () => {
    mountPanel();
    await flushPromises();
    expect(VirtualClinicAPI.getAlerts).not.toHaveBeenCalled();
  });

  it('shows the AI thinking, then the text as it is written, then the chart', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          { id: 1, role: 'user', status: 'done', content: 'Leads por mês?' },
          { id: 2, role: 'assistant', status: 'pending', content: null },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    expect(wrapper.find('[data-thinking]').exists()).toBe(true);

    emitter.emit('virtualClinicMessageDelta', { id: 2, content: 'Em outubro' });
    await flushPromises();
    expect(wrapper.text()).toContain('Em outubro');
    expect(wrapper.find('[data-thinking]').exists()).toBe(false);

    emitter.emit('virtualClinicMessageUpdated', {
      id: 2,
      role: 'assistant',
      status: 'done',
      content: 'Em outubro foram 40 leads.',
      attachments: [
        { type: 'bar', title: 'Leads', labels: ['out'], series: [] },
      ],
    });
    await flushPromises();
    expect(wrapper.findAllComponents({ name: 'ChatChart' })).toHaveLength(1);
    expect(wrapper.text()).toContain('Em outubro foram 40 leads.');
  });

  it('shows the routine the AI proposed and creates it only on confirm', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          {
            id: 9,
            role: 'assistant',
            status: 'done',
            content: 'Proposta pronta.',
            attachments: [
              {
                type: 'routine_proposal',
                agent_key: 'secretary',
                agent_name: 'Clara',
                prompt: 'Quem faltou ontem',
                trigger_type: 'schedule',
                schedule: { kind: 'daily', time: '08:00' },
                description: 'Todo dia às 08:00',
                silent: false,
              },
            ],
          },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    const card = wrapper.find('[data-routine-proposal]');
    expect(card.text()).toContain('Quem faltou ontem');
    expect(card.text()).toContain('Todo dia às 08:00');
    expect(VirtualClinicAPI.createRoutine).not.toHaveBeenCalled();
    expect(wrapper.findAllComponents({ name: 'ChatChart' })).toHaveLength(0);
  });

  it('shows what a routine of this teammate wrote on its own', async () => {
    const wrapper = mountPanel();
    await flushPromises();

    emitter.emit('virtualClinicMessageCreated', {
      id: 30,
      role: 'user',
      status: 'done',
      content: 'Quem faltou ontem',
      run_id: 4,
      persona: 'secretary',
    });
    emitter.emit('virtualClinicMessageCreated', {
      id: 31,
      role: 'user',
      status: 'done',
      content: 'Outro agente',
      run_id: 5,
      persona: 'manager',
    });
    await flushPromises();

    expect(wrapper.find('[data-run-badge]').exists()).toBe(true);
    expect(wrapper.text()).toContain('Quem faltou ontem');
    expect(wrapper.text()).not.toContain('Outro agente');
  });

  it('swaps send for Stop while the answer is written, and shows it stopped', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          { id: 40, role: 'assistant', status: 'pending', content: '' },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    await wrapper.find('[data-stop]').trigger('click');
    expect(VirtualClinicAPI.stopAnswer).toHaveBeenCalledWith('secretary', 40);

    emitter.emit('virtualClinicMessageUpdated', {
      id: 40,
      role: 'assistant',
      status: 'cancelled',
      content: 'Resposta interrompida.',
      persona: 'secretary',
    });
    await flushPromises();

    expect(wrapper.find('[data-cancelled]').text()).toContain(
      'VIRTUAL_CLINIC.CHAT.STOPPED'
    );
    expect(wrapper.find('[data-stop]').exists()).toBe(false);
  });

  it('shows the card of a write the teammate asked for', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          {
            id: 50,
            role: 'assistant',
            status: 'done',
            content: 'Pedi sua aprovação.',
            attachments: [{ type: 'pending_action', id: 77 }],
          },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    expect(VirtualClinicAPI.getPendingActions).toHaveBeenCalledWith({
      ids: [77],
    });
    expect(wrapper.find('[data-pending-action]').text()).toContain('retorno');
  });

  it('lists the steps of an answer with the same labels as the activity bar', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          {
            id: 61,
            role: 'assistant',
            status: 'done',
            content: 'Agenda cheia amanhã.',
            tool_calls: [
              {
                name: 'agendamentos_resumo',
                label_key: 'AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE',
              },
            ],
          },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    expect(wrapper.text()).toContain('AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE');
  });

  it('shows the sources and periods the server built', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          {
            id: 60,
            role: 'assistant',
            status: 'done',
            content: 'Foram 12 leads.',
            tool_calls: [{ name: 'funil_resumo' }],
            attachments: [
              {
                type: 'sources',
                items: [
                  {
                    tool: 'funil_resumo',
                    from: '2026-12-01',
                    to: '2026-12-07',
                  },
                  { tool: 'atendimento_agora' },
                ],
              },
            ],
          },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    const footer = wrapper.find('[data-sources]').text();
    expect(footer).toContain('01/12/2026');
    expect(footer).toContain('07/12/2026');
    expect(footer).toContain('VIRTUAL_CLINIC.CHAT.SOURCE_NOW');
  });

  it('pins a chart of the answer to the panel', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          {
            id: 70,
            role: 'assistant',
            status: 'done',
            content: 'Veja.',
            attachments: [
              {
                type: 'bar',
                title: 'Leads',
                labels: ['a'],
                series: [{ name: 'L', data: [1] }],
              },
            ],
          },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    await wrapper.find('[data-pin]').trigger('click');
    await flushPromises();

    expect(VirtualClinicAPI.pinChart).toHaveBeenCalledWith(70, 0);
  });

  it('shows who the teammate handed the question to', async () => {
    VirtualClinicAPI.getThread.mockResolvedValue({
      data: {
        messages: [
          {
            id: 80,
            role: 'assistant',
            status: 'done',
            content: 'O Financeiro confirmou o pagamento.',
            attachments: [
              {
                type: 'handoff',
                run_id: 9,
                from: 'secretary',
                to: 'financeiro_ab12',
                to_name: 'Financeiro',
                status: 'done',
              },
            ],
          },
        ],
      },
    });
    const wrapper = mountPanel();
    await flushPromises();

    expect(wrapper.find('[data-handoff]').text()).toContain('HANDOFF_DONE');
    expect(wrapper.find('[data-handoff]').text()).toContain('Financeiro');
  });
});
