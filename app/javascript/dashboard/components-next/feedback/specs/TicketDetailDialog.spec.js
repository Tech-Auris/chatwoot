import { ref } from 'vue';
import { mount } from '@vue/test-utils';
import TicketDetailDialog from '../TicketDetailDialog.vue';

const currentRole = ref('administrator');
const canApprove = ref(false);
const approvalRequired = ref(false);
const dispatch = vi.fn();

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({ useRouter: () => ({ push: vi.fn() }) }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch, getters: {} }),
  useMapGetter: key => {
    if (key === 'getCurrentRole') return currentRole;
    if (key === 'tickets/getUIFlags') return ref({});
    return ref(1);
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('../useTicketApproval', () => ({
  useTicketApproval: () => ({ canApprove, approvalRequired }),
}));

const OPEN_IN_CLICKUP = 'MEUS_TICKETS.DETAIL.OPEN_IN_CLICKUP';

const mountWith = async ticket => {
  const wrapper = mount(TicketDetailDialog, {
    global: {
      stubs: {
        Dialog: {
          template: '<div><slot /></div>',
          methods: { open() {}, close() {} },
        },
        Button: {
          emits: ['click'],
          props: ['label', 'disabled'],
          template:
            '<button :disabled="disabled" @click="$emit(\'click\')">{{ label }}</button>',
        },
      },
    },
  });
  wrapper.vm.openWith({ display_id: 7, sync_status: 'synced', ...ticket });
  await wrapper.vm.$nextTick();
  return wrapper;
};

const clickupButton = wrapper =>
  wrapper.findAll('button').find(b => b.text() === OPEN_IN_CLICKUP);

describe('TicketDetailDialog ClickUp button', () => {
  beforeEach(() => {
    currentRole.value = 'administrator';
    vi.spyOn(window, 'open').mockImplementation(() => null);
  });

  afterEach(() => vi.restoreAllMocks());

  it('opens the ticket task URL in a new tab', async () => {
    const wrapper = await mountWith({
      clickup_task_id: 'abc123',
      clickup_task_url: 'https://app.clickup.com/t/abc123',
    });

    await clickupButton(wrapper).trigger('click');

    expect(window.open).toHaveBeenCalledWith(
      'https://app.clickup.com/t/abc123',
      '_blank'
    );
  });

  it('builds the URL from the task id when the ticket has no URL', async () => {
    const wrapper = await mountWith({ clickup_task_id: 'abc123' });

    await clickupButton(wrapper).trigger('click');

    expect(window.open).toHaveBeenCalledWith(
      'https://app.clickup.com/t/90132001451/abc123',
      '_blank'
    );
  });

  it('hides the button for non-administrators', async () => {
    currentRole.value = 'manager';
    const wrapper = await mountWith({ clickup_task_id: 'abc123' });

    expect(clickupButton(wrapper)).toBeUndefined();
  });
});

const buttonWithLabel = (wrapper, label) =>
  wrapper.findAll('button').find(b => b.text() === label);

describe('TicketDetailDialog manager approval', () => {
  beforeEach(() => {
    currentRole.value = 'manager';
    canApprove.value = true;
    approvalRequired.value = true;
    dispatch.mockReset();
  });

  const pendingTicket = {
    id: 103,
    approval_status: 'pending',
    sync_status: 'pending_sync',
    relatar_problema: 'A IA informou R$ 600,00.',
    comportamento_esperado: 'Informar R$ 650,00.',
  };

  it('lets the approver approve with the edited text', async () => {
    dispatch.mockResolvedValue({});
    const wrapper = await mountWith(pendingTicket);

    await wrapper
      .find('#ticket-draft-expected')
      .setValue('Informar R$ 700,00.');
    await buttonWithLabel(wrapper, 'MEUS_TICKETS.APPROVAL.APPROVE').trigger(
      'click'
    );

    expect(dispatch).toHaveBeenCalledWith('tickets/decide', {
      id: 103,
      action: 'approve',
      payload: {
        relatarProblema: 'A IA informou R$ 600,00.',
        comportamentoEsperado: 'Informar R$ 700,00.',
      },
    });
  });

  it('requires a reason to reject', async () => {
    dispatch.mockResolvedValue({});
    const wrapper = await mountWith(pendingTicket);
    const reject = () =>
      buttonWithLabel(wrapper, 'MEUS_TICKETS.APPROVAL.REJECT');

    expect(reject().attributes('disabled')).toBeDefined();

    await wrapper
      .find('#ticket-rejection-reason')
      .setValue('Valor certo é 650');
    await reject().trigger('click');

    expect(dispatch).toHaveBeenCalledWith('tickets/decide', {
      id: 103,
      action: 'reject',
      payload: { reason: 'Valor certo é 650' },
    });
  });

  it('only shows the waiting notice to who cannot approve', async () => {
    canApprove.value = false;
    currentRole.value = 'agent';
    const wrapper = await mountWith(pendingTicket);

    expect(wrapper.text()).toContain('MEUS_TICKETS.APPROVAL.WAITING');
    expect(wrapper.find('#ticket-draft-expected').exists()).toBe(false);
    expect(
      buttonWithLabel(wrapper, 'MEUS_TICKETS.APPROVAL.APPROVE')
    ).toBeUndefined();
  });

  it('hides "add more information" from agents while approval is on', async () => {
    canApprove.value = false;
    currentRole.value = 'agent';
    const wrapper = await mountWith({
      approval_status: 'approved',
      clickup_task_id: 'abc',
    });

    expect(wrapper.find('#ticket-add-comment').exists()).toBe(false);
  });

  it('shows who rejected it and why', async () => {
    const wrapper = await mountWith({
      approval_status: 'rejected',
      approved_by: { id: 1, name: 'Carla' },
      approval_decided_at: '2026-12-09T13:12:00Z',
      rejection_reason: 'Não muda a saudação',
    });

    expect(wrapper.text()).toContain('MEUS_TICKETS.APPROVAL.REJECTED_BY');
    expect(wrapper.text()).toContain('Não muda a saudação');
  });
});
