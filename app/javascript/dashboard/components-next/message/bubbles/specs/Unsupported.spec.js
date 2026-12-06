import { defineComponent, ref, computed } from 'vue';
import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import Unsupported from '../Unsupported.vue';
import { provideMessageContext } from '../../provider.js';

vi.mock('dashboard/composables/useInbox', () => ({
  useInbox: () => ({
    isAFacebookInbox: computed(() => false),
    isAnInstagramChannel: computed(() => false),
    isATiktokChannel: computed(() => false),
    isAWhatsAppChannel: computed(() => true),
  }),
}));

const mountUnsupported = (contentAttributes, messageType = 0) => {
  const TestHost = defineComponent({
    components: { Unsupported },
    setup() {
      provideMessageContext({
        inboxId: ref(1),
        contentAttributes: ref(contentAttributes),
        messageType: ref(messageType),
      });
    },
    template: '<Unsupported />',
  });

  const i18n = createI18n({
    legacy: false,
    locale: 'en',
    messages: {
      en: {
        CONVERSATION: {
          UNSUPPORTED_MESSAGE_WHATSAPP:
            'This message is unsupported. You can view it on WhatsApp.',
          VIEW_ONCE_MESSAGE_WHATSAPP:
            'WhatsApp does not deliver view-once messages to linked devices.',
          UNSUPPORTED_MESSAGE_REASON: 'Reason given by WhatsApp: {reason}',
        },
      },
    },
  });

  return mount(TestHost, {
    global: {
      plugins: [i18n],
      stubs: { BaseBubble: { template: '<div><slot /></div>' } },
    },
  });
};

describe('Unsupported', () => {
  it('names a view-once message instead of blaming an unknown type', () => {
    const wrapper = mountUnsupported({ isUnsupported: true, isViewOnce: true });

    expect(wrapper.text()).toBe(
      'WhatsApp does not deliver view-once messages to linked devices.'
    );
  });

  it('falls back to the channel copy when the type is simply unknown', () => {
    const wrapper = mountUnsupported({ isUnsupported: true });

    expect(wrapper.text()).toBe(
      'This message is unsupported. You can view it on WhatsApp.'
    );
  });

  it("shows Meta's reason for not delivering the content", () => {
    const wrapper = mountUnsupported({
      isUnsupported: true,
      unsupportedReason: {
        code: 131051,
        title: 'Message type unknown',
        details: 'Message type is currently not supported',
      },
    });

    expect(wrapper.text()).toContain(
      'Reason given by WhatsApp: 131051 - Message type unknown - Message type is currently not supported'
    );
  });

  it('reads the reason older received messages kept in externalError', () => {
    const wrapper = mountUnsupported({
      isUnsupported: true,
      externalError: '131060 - This message is unavailable.',
    });

    expect(wrapper.text()).toContain(
      'Reason given by WhatsApp: 131060 - This message is unavailable.'
    );
  });

  it('does not treat an outgoing send error as the reason', () => {
    const wrapper = mountUnsupported(
      { isUnsupported: true, externalError: '131026 - Undeliverable' },
      1
    );

    expect(wrapper.text()).not.toContain('Reason given by WhatsApp');
  });
});
