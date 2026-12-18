import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import PendingActionCard from '../components/PendingActionCard.vue';
import ApprovalsTab from '../components/hub/ApprovalsTab.vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    getPendingActions: vi.fn(),
    approvePendingAction: vi.fn(),
    refusePendingAction: vi.fn(),
    registerUpgradeInterest: vi.fn(() => Promise.resolve()),
  },
}));

const action = {
  id: 5,
  agent_key: 'secretary',
  action_key: 'agendar_mensagem',
  status: 'pending',
  token: 'one-use',
  params: { conversa: 12, texto: 'Lembrete', quando: '2026-12-20T09:00' },
  fields: ['texto', 'quando'],
  summary: 'Agendar mensagem para 20/12/2026 09:00: "Lembrete"',
  target: 'Conversa #12 · Paciente Teste',
  reason: 'Pediu lembrete',
};

// The real Button, so the clicks reach the card.
const mountCard = (props = {}) =>
  mount(PendingActionCard, {
    props: { action: { ...action }, agentName: 'Clara', ...props },
  });

describe('PendingActionCard', () => {
  beforeEach(() => vi.clearAllMocks());

  it('shows what changes, on whom and why', () => {
    const text = mountCard().text();

    expect(text).toContain('Agendar mensagem');
    expect(text).toContain('Conversa #12');
    expect(text).toContain('VIRTUAL_CLINIC.ACTIONS.WHY');
  });

  it('approves with the one-use token and shows the result', async () => {
    VirtualClinicAPI.approvePendingAction.mockResolvedValue({
      data: { ...action, status: 'executed' },
    });
    const wrapper = mountCard();

    await wrapper.find('[data-approve]').trigger('click');
    await flushPromises();

    expect(VirtualClinicAPI.approvePendingAction).toHaveBeenCalledWith(
      5,
      'one-use',
      undefined
    );
    expect(wrapper.emitted('decided')[0][0].status).toBe('executed');
  });

  it('approves the edited version', async () => {
    VirtualClinicAPI.approvePendingAction.mockResolvedValue({
      data: { ...action, status: 'executed' },
    });
    const wrapper = mountCard();

    await wrapper.find('[data-edit]').trigger('click');
    await wrapper.find('[data-field="texto"]').setValue('Lembrete editado');
    await wrapper.find('[data-approve]').trigger('click');
    await flushPromises();

    expect(VirtualClinicAPI.approvePendingAction).toHaveBeenCalledWith(
      5,
      'one-use',
      {
        texto: 'Lembrete editado',
        quando: '2026-12-20T09:00',
      }
    );
  });

  it('refuses, and shows the error the server gives', async () => {
    VirtualClinicAPI.refusePendingAction.mockRejectedValue({
      response: { data: { error: 'Esse pedido já foi decidido.' } },
    });
    const wrapper = mountCard();

    await wrapper.find('[data-refuse]').trigger('click');
    await flushPromises();

    expect(VirtualClinicAPI.refusePendingAction).toHaveBeenCalledWith(
      5,
      'one-use'
    );
    expect(wrapper.text()).toContain('Esse pedido já foi decidido.');
  });

  it('has no buttons once decided', () => {
    const wrapper = mountCard({
      action: { ...action, status: 'executed', edited: true },
    });

    expect(wrapper.find('[data-approve]').exists()).toBe(false);
    expect(wrapper.find('[data-status]').text()).toContain(
      'VIRTUAL_CLINIC.ACTIONS.STATUS.EXECUTED'
    );
  });
});

describe('ApprovalsTab', () => {
  beforeEach(() => vi.clearAllMocks());

  it('lists what waits for approval', async () => {
    VirtualClinicAPI.getPendingActions.mockResolvedValue({
      data: { pending_actions: [action] },
    });
    const wrapper = mount(ApprovalsTab, {
      props: {
        aiTeam: { members: [{ persona: 'secretary', name: 'Clara' }] },
        locks: { write_actions: false },
      },
    });
    await flushPromises();

    expect(wrapper.findAll('[data-pending-action]')).toHaveLength(1);
    expect(wrapper.findComponent(PendingActionCard).props('agentName')).toBe(
      'Clara'
    );
  });

  it('shows the padlock on Free without calling the API', async () => {
    const wrapper = mount(ApprovalsTab, {
      props: { aiTeam: { members: [] }, locks: { write_actions: true } },
    });
    await flushPromises();

    expect(VirtualClinicAPI.getPendingActions).not.toHaveBeenCalled();
    expect(wrapper.find('[data-locked="true"]').exists()).toBe(true);
  });
});
