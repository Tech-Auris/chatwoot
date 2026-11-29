import { mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import WaitForm from '../WaitForm.vue';
import { isWaitTooLong } from '../shared/validators';
import { buildStore, lastEmitted } from './helpers';

const mountForm = modelValue =>
  mount(WaitForm, {
    props: {
      modelValue,
      node: { id: 'n_wait', type: 'wait' },
      flow: { id: 1 },
    },
    global: { plugins: [buildStore()] },
  });

const errorText = wrapper =>
  wrapper.find('[data-test="form-field-error"]').exists()
    ? wrapper.find('[data-test="form-field-error"]').text()
    : '';

describe('WaitForm', () => {
  it('fills the defaults (2 hours)', () => {
    const wrapper = mountForm({});

    expect(wrapper.find('input[data-test="wait-amount"]').element.value).toBe(
      '2'
    );
    expect(errorText(wrapper)).toBe('');
  });

  it('accepts exactly 30 days', () => {
    const wrapper = mountForm({ mode: 'duration', amount: 30, unit: 'days' });

    expect(errorText(wrapper)).toBe('');
  });

  it('shows an inline error above the field past 30 days', async () => {
    const wrapper = mountForm({ mode: 'duration', amount: 30, unit: 'days' });

    await wrapper.find('input[data-test="wait-amount"]').setValue('31');
    await nextTick();

    expect(errorText(wrapper)).toBe('The wait can be at most 30 days.');
    expect(lastEmitted(wrapper)).toMatchObject({ amount: 31, unit: 'days' });
  });

  it('counts the unit when checking the limit', () => {
    expect(
      isWaitTooLong({ mode: 'duration', amount: 720, unit: 'hours' })
    ).toBe(false);
    expect(
      isWaitTooLong({ mode: 'duration', amount: 721, unit: 'hours' })
    ).toBe(true);
    expect(
      isWaitTooLong({ mode: 'duration', amount: 43201, unit: 'minutes' })
    ).toBe(true);
    expect(
      isWaitTooLong({ mode: 'until_time', amount: 99, unit: 'days' })
    ).toBe(false);
  });

  it('asks for a time and weekdays when waiting until a time', async () => {
    const wrapper = mountForm({ mode: 'duration' });

    await wrapper.find('[data-test="choice-until_time"]').trigger('click');
    await nextTick();

    expect(wrapper.find('input[type="time"]').exists()).toBe(true);
    expect(lastEmitted(wrapper)).toMatchObject({
      mode: 'until_time',
      time: '09:00',
      weekdays_only: true,
    });
  });

  it('explains the optional "Patient replied" output', () => {
    const wrapper = mountForm({});

    expect(wrapper.text()).toContain('"Patient replied" (optional)');
  });
});
