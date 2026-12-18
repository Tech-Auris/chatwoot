import { mount, flushPromises } from '@vue/test-utils';
import { computed } from 'vue';
import ProfessionalLoginAccess from '../ProfessionalLoginAccess.vue';
import ProfessionalsAPI from 'dashboard/api/professionals';

const plan = { padrao: true };
const role = { current: 'administrator' };
const openInvite = vi.fn();

vi.mock('dashboard/api/professionals', () => ({
  default: {
    grantAccess: vi.fn(() =>
      Promise.resolve({
        data: { payload: { access: { status: 'invited', email: 'a@b.co' } } },
      })
    ),
    revokeAccess: vi.fn(() =>
      Promise.resolve({
        data: { payload: { access: { status: 'none', email: null } } },
      })
    ),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/useErpPlan', () => ({
  useErpPlan: () => ({
    isPadrao: computed(() => plan.padrao),
    isFree: computed(() => !plan.padrao),
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => computed(() => role.current),
}));

const ButtonStub = {
  props: ['label', 'disabled'],
  emits: ['click'],
  template:
    '<button :disabled="disabled" @click="$emit(\'click\')">{{ label }}</button>',
};
const InputStub = {
  props: ['modelValue'],
  emits: ['update:modelValue'],
  template:
    '<input :value="modelValue" @input="$emit(\'update:modelValue\', $event.target.value)" />',
};
const DialogStub = {
  emits: ['confirm'],
  methods: { open: vi.fn(), close: vi.fn() },
  template: '<div class="dialog" @click="$emit(\'confirm\')" />',
};

const mountAccess = (access = { status: 'none', email: null }) =>
  mount(ProfessionalLoginAccess, {
    props: { professional: { id: 7, name: 'Dra. Ana', access } },
    global: {
      stubs: {
        Button: ButtonStub,
        Input: InputStub,
        Dialog: DialogStub,
        UpgradeInviteDialog: {
          methods: { open: openInvite },
          template: '<i />',
        },
      },
    },
  });

const button = (wrapper, label) =>
  wrapper.findAll('button').find(item => item.text() === label);

describe('ProfessionalLoginAccess', () => {
  beforeEach(() => {
    plan.padrao = true;
    role.current = 'administrator';
    vi.clearAllMocks();
  });

  it('invites the professional by e-mail and reports the new status', async () => {
    const wrapper = mountAccess();

    await wrapper.find('input').setValue('a@b.co');
    await button(wrapper, 'PROFESSIONAL_PORTAL.ACCESS.GRANT').trigger('click');
    await flushPromises();

    expect(ProfessionalsAPI.grantAccess).toHaveBeenCalledWith(7, 'a@b.co');
    expect(wrapper.emitted('changed')[0][0].access.status).toBe('invited');
  });

  it('removes an existing login after the confirmation', async () => {
    const wrapper = mountAccess({ status: 'active', email: 'a@b.co' });

    expect(wrapper.text()).toContain(
      'PROFESSIONAL_PORTAL.ACCESS.STATUS.ACTIVE'
    );
    await wrapper.find('.dialog').trigger('click');
    await flushPromises();

    expect(ProfessionalsAPI.revokeAccess).toHaveBeenCalledWith(7);
  });

  it('only lets administrators change the login', () => {
    role.current = 'manager';
    const wrapper = mountAccess();

    expect(wrapper.text()).toContain('PROFESSIONAL_PORTAL.ACCESS.ADMIN_ONLY');
    expect(wrapper.find('input').exists()).toBe(false);
  });

  it('carries a padlock on the Free plan and opens the upgrade invite', async () => {
    plan.padrao = false;
    const wrapper = mountAccess();

    await button(wrapper, 'PROFESSIONAL_PORTAL.ACCESS.GRANT').trigger('click');

    expect(openInvite).toHaveBeenCalledWith('professional_login');
    expect(ProfessionalsAPI.grantAccess).not.toHaveBeenCalled();
  });
});
