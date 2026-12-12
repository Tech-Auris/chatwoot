import { mount } from '@vue/test-utils';
import AutomationActionMessageInput from '../AutomationActionMessageInput.vue';

const mountInput = modelValue =>
  mount(AutomationActionMessageInput, {
    props: { modelValue, conditions: [] },
    global: {
      stubs: {
        WootMessageEditor: true,
        AutomationActionTemplateFallback: true,
      },
      mocks: { $t: key => key },
    },
  });

describe('AutomationActionMessageInput', () => {
  it('adds the marketing option as the third param', async () => {
    const wrapper = mountInput(['Promoção']);

    await wrapper.find('button[role="switch"]').trigger('click');

    expect(wrapper.emitted('update:modelValue').at(-1)[0]).toEqual([
      'Promoção',
      null,
      { marketing: true },
    ]);
  });

  it('drops the option when it is turned off', async () => {
    const wrapper = mountInput(['Promoção', null, { marketing: true }]);

    await wrapper.find('button[role="switch"]').trigger('click');

    expect(wrapper.emitted('update:modelValue').at(-1)[0]).toEqual([
      'Promoção',
    ]);
  });
});
