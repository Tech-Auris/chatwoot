import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import WhatsappPaymentBanner from '../WhatsappPaymentBanner.vue';
import InboxHealthAPI from 'dashboard/api/inboxHealth';

const KEY = 'CONVERSATION.INBOX.WHATSAPP_PAYMENT_ISSUE';

const role = { isAdmin: ref(false), isManager: ref(false) };
const dispatch = vi.fn(() => Promise.resolve());

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAdmin', () => ({ useAdmin: () => role }));
vi.mock('dashboard/api/inboxHealth', () => ({
  default: { recheckPaymentIssue: vi.fn() },
}));

const issue = { since: '2026-12-09T10:00:00-03:00', source: 'send_failure' };

const mountBanner = (inbox = {}) =>
  mount(WhatsappPaymentBanner, {
    props: {
      inbox: {
        id: 7,
        provider: 'whatsapp_cloud',
        provider_connection: {
          health: { business_id: '987' },
          payment_issue: issue,
        },
        ...inbox,
      },
    },
    global: {
      stubs: {
        NextButton: {
          props: ['label'],
          emits: ['click'],
          template: '<button @click="$emit(\'click\')">{{ label }}</button>',
        },
      },
    },
  });

describe('WhatsappPaymentBanner', () => {
  beforeEach(() => {
    role.isAdmin.value = false;
    role.isManager.value = false;
    dispatch.mockClear();
  });

  it('renders nothing when the number has no payment issue', () => {
    const banner = mountBanner({ provider_connection: { health: {} } });
    expect(banner.html()).toBe('<!--v-if-->');
  });

  it('renders nothing for a Baileys number', () => {
    expect(mountBanner({ provider: 'baileys' }).html()).toBe('<!--v-if-->');
  });

  it('tells an agent to warn the administrator, without buttons', () => {
    const banner = mountBanner();

    expect(banner.text()).toBe(`${KEY}.MESSAGE_CONTACT_ADMIN`);
    expect(banner.findAll('button')).toHaveLength(0);
  });

  it('gives an admin the link to Meta and the recheck', () => {
    role.isAdmin.value = true;
    const open = vi.spyOn(window, 'open').mockImplementation(() => null);
    const banner = mountBanner();

    expect(banner.text()).toContain(`${KEY}.MESSAGE`);
    const [openMeta] = banner.findAll('button');
    openMeta.trigger('click');

    expect(open).toHaveBeenCalledWith(
      'https://business.facebook.com/latest/whatsapp_manager/phone_numbers/?business_id=987&tab=phone-numbers',
      '_blank',
      'noopener,noreferrer'
    );
  });

  it('drops the alert from the inbox when Meta no longer reports it', async () => {
    role.isManager.value = true;
    InboxHealthAPI.recheckPaymentIssue.mockResolvedValue({
      data: { payment_issue: null },
    });
    const banner = mountBanner();

    await banner.findAll('button')[1].trigger('click');
    await flushPromises();

    expect(InboxHealthAPI.recheckPaymentIssue).toHaveBeenCalledWith(7);
    expect(dispatch).toHaveBeenCalledWith('inboxes/updateProviderConnection', {
      id: 7,
      providerConnection: { health: { business_id: '987' } },
    });
  });
});
