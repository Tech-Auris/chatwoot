import { mount } from '@vue/test-utils';
import AutomationActionScheduledMessageInput from '../AutomationActionScheduledMessageInput.vue';
import AutomationActionToggle from '../AutomationActionToggle.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn() }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const ADVANCE_LABEL =
  'AUTOMATION.ACTION.SCHEDULED_MESSAGE_ADVANCE_ON_SEND_LABEL';
const CANCEL_LABEL =
  'AUTOMATION.ACTION.SCHEDULED_MESSAGE_CANCEL_ON_STAGE_EXIT_LABEL';

const mountInput = props =>
  mount(AutomationActionScheduledMessageInput, {
    props: { modelValue: [{ delay_minutes: 60 }], ...props },
    global: {
      mocks: { $t: key => key },
      stubs: {
        WootMessageEditor: true,
        DurationInput: true,
        FileUpload: true,
        NextButton: true,
        AutomationActionTemplateFallback: true,
      },
    },
  });

const toggle = (wrapper, label) =>
  wrapper
    .findAllComponents(AutomationActionToggle)
    .find(item => item.props('label') === label);

describe('AutomationActionScheduledMessageInput', () => {
  it('offers moving to the next stage only with a clinic pipeline stage condition', () => {
    const agendamento = mountInput({
      conditions: [{ attribute_key: 'funnel_stage_id', values: [1] }],
    });
    expect(toggle(agendamento, CANCEL_LABEL)).toBeTruthy();
    expect(toggle(agendamento, ADVANCE_LABEL)).toBeUndefined();

    const pipeline = mountInput({
      conditions: [{ attribute_key: 'pipeline_stage_id', values: [7] }],
    });
    expect(toggle(pipeline, ADVANCE_LABEL)).toBeTruthy();
  });

  it('turns on and locks "cancel if the contact leaves the stage"', async () => {
    const wrapper = mountInput({
      conditions: [{ attribute_key: 'pipeline_stage_id', values: [7] }],
    });

    toggle(wrapper, ADVANCE_LABEL).vm.$emit('update:modelValue', true);
    const params = wrapper.emitted('update:modelValue').at(-1)[0][0];
    expect(params).toMatchObject({
      advance_on_send: true,
      cancel_on_stage_exit: true,
    });

    await wrapper.setProps({ modelValue: [params] });
    expect(toggle(wrapper, CANCEL_LABEL).props('disabled')).toBe(true);
  });
});
