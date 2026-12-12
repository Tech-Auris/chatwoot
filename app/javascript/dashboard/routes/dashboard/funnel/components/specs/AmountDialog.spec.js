import { mount } from '@vue/test-utils';
import AmountDialog from '../AmountDialog.vue';

const mountDialog = (props = {}) =>
  mount(AmountDialog, {
    props: { kind: 'realized', suggestion: 1200, locale: 'pt_BR', ...props },
    global: {
      stubs: {
        Dialog: {
          emits: ['confirm', 'close'],
          template:
            '<div><slot /><button class="confirm" @click="$emit(\'confirm\')" /></div>',
          methods: { open: vi.fn(), close: vi.fn() },
        },
      },
    },
  });

describe('AmountDialog', () => {
  it('confirms without a value when the suggestion is kept', async () => {
    const wrapper = mountDialog();

    await wrapper.find('button.confirm').trigger('click');

    expect(wrapper.emitted('confirm')).toEqual([[null]]);
  });

  it('confirms the typed value, read as cents', async () => {
    const wrapper = mountDialog();

    await wrapper.find('input[value="type"]').setValue();
    await wrapper.find('input[inputmode="numeric"]').setValue('150000');
    await wrapper.find('button.confirm').trigger('click');

    expect(wrapper.emitted('confirm')).toEqual([[1500]]);
  });

  it('hides the keep option when there is nothing to keep', () => {
    const wrapper = mountDialog({ suggestion: 0 });

    expect(wrapper.find('input[value="keep"]').exists()).toBe(false);
  });
});
