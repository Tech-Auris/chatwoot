import { mount, flushPromises } from '@vue/test-utils';
import UpgradeInviteDialog from '../UpgradeInviteDialog.vue';
import PlanUpgradeEventsAPI from 'dashboard/api/planUpgradeEvents';

vi.mock('dashboard/api/planUpgradeEvents', () => ({
  default: { create: vi.fn(() => Promise.resolve({ data: {} })) },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const DialogStub = {
  props: ['confirmButtonLabel', 'showCancelButton'],
  emits: ['confirm'],
  methods: { open: vi.fn(), close: vi.fn() },
  template:
    '<div><slot /><button class="confirm" @click="$emit(\'confirm\')">{{ confirmButtonLabel }}</button></div>',
};

const mountDialog = () =>
  mount(UpgradeInviteDialog, { global: { stubs: { Dialog: DialogStub } } });

describe('UpgradeInviteDialog', () => {
  beforeEach(() => PlanUpgradeEventsAPI.create.mockClear());

  it('records the padlock click with its screen when it opens', () => {
    const wrapper = mountDialog();

    wrapper.vm.open('agenda_new');

    expect(PlanUpgradeEventsAPI.create).toHaveBeenCalledWith({
      kind: 'lock_click',
      screen: 'agenda_new',
    });
    expect(wrapper.text()).toContain('PRONTUARIO_UPGRADE.TEXT');
  });

  it('records the interest on "Contratar" and thanks the user', async () => {
    const wrapper = mountDialog();
    wrapper.vm.open('proposals');

    await wrapper.find('.confirm').trigger('click');
    await flushPromises();

    expect(PlanUpgradeEventsAPI.create).toHaveBeenLastCalledWith({
      kind: 'contract_click',
      screen: 'proposals',
    });
    expect(wrapper.text()).toContain('PRONTUARIO_UPGRADE.SENT');
    expect(wrapper.find('.confirm').text()).toBe('PRONTUARIO_UPGRADE.CLOSE');
  });
});
