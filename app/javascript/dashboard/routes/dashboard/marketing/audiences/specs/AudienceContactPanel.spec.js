import { mount } from '@vue/test-utils';
import AudienceContactPanel from '../components/AudienceContactPanel.vue';
import AudienceConversationLink from '../components/AudienceConversationLink.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: 1 } }),
  useRouter: () => ({
    resolve: ({ name, params }) => ({
      href: `/${name}/${params.conversation_id || params.contactId}`,
    }),
  }),
}));

const contact = {
  id: 7,
  name: 'Mariana Souza',
  phone_number: '+5511900000001',
  funnel_stage: 'Perdido',
  origem: 'Instagram',
  loss_reason: 'Parou de responder',
  conversation_display_id: 42,
  conversation_accessible: true,
};

const global = { directives: { tooltip: {} }, stubs: { Button: true } };

describe('Audience conversation link', () => {
  const mountLink = attributes =>
    mount(AudienceConversationLink, {
      props: { contact: { ...contact, ...attributes } },
      global,
    });

  it('opens the conversation in a new tab', () => {
    const link = mountLink().find('a');

    expect(link.attributes('href')).toBe('/inbox_conversation/42');
    expect(link.attributes('target')).toBe('_blank');
  });

  it('says so when the contact has no conversation', () => {
    const wrapper = mountLink({ conversation_display_id: null });

    expect(wrapper.text()).toContain('AUDIENCES.SHOW.NO_CONVERSATION');
    expect(wrapper.find('a').exists()).toBe(false);
  });

  it('is disabled for an inbox the member cannot see', () => {
    const wrapper = mountLink({ conversation_accessible: false });

    expect(wrapper.find('a').exists()).toBe(false);
    expect(wrapper.find('button-stub').attributes()).toHaveProperty('disabled');
  });
});

describe('Audience contact panel', () => {
  it('shows the contact and opens the full contact in a new tab', async () => {
    const wrapper = mount(AudienceContactPanel, {
      props: { contact },
      global,
    });

    expect(wrapper.text()).toContain('Mariana Souza');
    expect(wrapper.text()).toContain('Instagram');
    expect(wrapper.text()).toContain('Parou de responder');
    const links = wrapper.findAll('a').map(a => a.attributes('href'));
    expect(links).toEqual(['/inbox_conversation/42', '/contacts_edit/7']);

    await wrapper.find('button-stub').trigger('click');
    expect(wrapper.emitted('close')).toBeTruthy();
  });
});
