import { flushPromises, mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import StartForm from '../StartForm.vue';
import FlowEventTrigger from '../shared/FlowEventTrigger.vue';
import AutomationInstantTrigger from 'dashboard/routes/dashboard/settings/automation/components/AutomationInstantTrigger.vue';
import AutomationWaitCondition from 'dashboard/routes/dashboard/settings/automation/components/AutomationWaitCondition.vue';
import { lastEmitted } from './helpers';
import { buildFlowStore } from './storeFixtures';

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1' } }),
}));

const FLOW = { id: 1, trigger: { type: 'manual' }, draft_graph: { nodes: [] } };

const mountForm = (modelValue, flow = FLOW, storeOptions = {}) =>
  mount(StartForm, {
    props: { modelValue, node: { id: 'start', type: 'start' }, flow },
    global: { plugins: [buildFlowStore(storeOptions)] },
  });

const errors = wrapper =>
  wrapper.findAll('[data-test="form-field-error"]').map(error => error.text());

describe('StartForm', () => {
  it('shows only the settings of the gatilho picked in the +', () => {
    const wrapper = mountForm({ type: 'manual' });

    expect(wrapper.find('[id^="flow-trigger-"]').exists()).toBe(false);
    expect(wrapper.text()).toContain('skip the inbox, audience');
  });

  it('keeps the inbox, audience and exclusions for the message triggers only', () => {
    const started = mountForm({ type: 'conversation_started' });
    const scheduled = mountForm({ type: 'scheduled' });

    expect(started.text()).toContain('enter if');
    expect(started.text()).toContain('the flow starts in any inbox');
    expect(scheduled.text()).not.toContain('enter if');
  });

  it('asks the pipeline trigger for its stages', () => {
    const wrapper = mountForm({ type: 'pipeline_stage' });

    expect(errors(wrapper)).toEqual(['Choose at least one stage.']);
    expect(
      mountForm({ type: 'pipeline_stage', pipeline_stage_ids: [31] }).text()
    ).not.toContain('Choose at least one stage.');
  });

  it('asks the scheduled trigger for days and an audience', async () => {
    const wrapper = mountForm({
      type: 'scheduled',
      schedule: { time: '09:00', days: [], label_ids: [] },
    });

    expect(errors(wrapper)).toEqual([
      'Choose at least one day.',
      'Choose at least one label or stage.',
    ]);

    wrapper.vm.$.setupState.form.schedule.days = [1];
    wrapper.vm.$.setupState.form.schedule.label_ids = [1];
    await nextTick();

    expect(errors(wrapper)).toEqual([]);
    expect(lastEmitted(wrapper).schedule).toMatchObject({
      time: '09:00',
      days: [1],
      label_ids: [1],
    });
  });

  it('shows the webhook address of a saved webhook flow and the body format', () => {
    const flow = {
      ...FLOW,
      trigger: { type: 'webhook' },
      webhook_url: 'https://app.example.com/webhooks/flows/abc',
    };
    const wrapper = mountForm({ type: 'webhook' }, flow);

    expect(wrapper.find('[data-test="webhook-url"]').text()).toBe(
      'https://app.example.com/webhooks/flows/abc'
    );
    expect(wrapper.text()).toContain('"phone_number"');
  });

  it('waits for the save before showing a webhook address', () => {
    const wrapper = mountForm({ type: 'webhook' });

    expect(wrapper.find('[data-test="webhook-url"]').exists()).toBe(false);
    expect(wrapper.text()).toContain('to get the address');
  });

  it('edits an event with the Automations editor and keeps it in their format', async () => {
    const wrapper = mountForm({
      type: 'event',
      event: {
        event_name: 'conversation_created',
        conditions: [
          {
            attribute_key: 'status',
            filter_operator: 'equal_to',
            values: ['open'],
            query_operator: null,
            custom_attribute_type: '',
          },
        ],
        execution_delay: null,
        execution_delay_trigger: null,
      },
    });
    await flushPromises();
    await nextTick();

    expect(wrapper.findComponent(AutomationInstantTrigger).exists()).toBe(true);
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
    // The gatilho is the event: no event to pick, no run type to choose.
    expect(wrapper.find('select').exists()).toBe(false);
    expect(wrapper.text()).not.toContain('When should this rule run?');

    const { automation } =
      wrapper.findComponent(FlowEventTrigger).vm.$.setupState;
    automation.event_name = 'conversation_updated';
    await nextTick();

    expect(lastEmitted(wrapper).event).toEqual({
      event_name: 'conversation_updated',
      conditions: [
        {
          attribute_key: 'status',
          filter_operator: 'equal_to',
          values: ['open'],
          custom_attribute_type: '',
        },
      ],
      execution_delay: null,
      execution_delay_trigger: null,
    });
  });

  it('opens a saved wait on the Automations wait editor', async () => {
    const wrapper = mountForm({
      type: 'event',
      event: {
        event_name: 'message_created',
        conditions: [
          {
            attribute_key: 'message_type',
            filter_operator: 'equal_to',
            values: ['outgoing'],
            query_operator: 'and',
          },
          {
            attribute_key: 'private_note',
            filter_operator: 'equal_to',
            values: [false],
            query_operator: null,
          },
        ],
        execution_delay: 120,
        execution_delay_trigger: null,
      },
    });
    await flushPromises();
    await nextTick();

    expect(wrapper.findComponent(AutomationWaitCondition).exists()).toBe(true);
    expect(
      wrapper.findComponent(AutomationWaitCondition).props('lockedTrigger')
    ).toBe('customer_unresponsive');
    expect(wrapper.text()).not.toContain('When should this rule run?');
  });

  // A saved "Cliente não respondeu" with its inboxes: the inbox options are the store's own
  // records, and the editor used to stay on the instant event (no time, no saving).
  const savedUnresponsive = (executionDelay = 720) => ({
    type: 'event',
    wait: 'customer_unresponsive',
    event: {
      event_name: 'message_created',
      conditions: [
        {
          attribute_key: 'message_type',
          filter_operator: 'equal_to',
          values: ['outgoing'],
          query_operator: 'and',
        },
        {
          attribute_key: 'private_note',
          filter_operator: 'equal_to',
          values: [false],
          query_operator: 'and',
        },
        {
          attribute_key: 'inbox_id',
          filter_operator: 'equal_to',
          values: [7],
          query_operator: null,
        },
      ],
      execution_delay: executionDelay,
      execution_delay_trigger: null,
    },
  });

  it('shows the saved time of a wait with inboxes and saves a new one', async () => {
    const wrapper = mountForm(savedUnresponsive(720));
    await flushPromises();
    await nextTick();

    const waitEditor = wrapper.findComponent(AutomationWaitCondition);
    expect(waitEditor.exists()).toBe(true);
    expect(wrapper.findComponent(AutomationInstantTrigger).exists()).toBe(
      false
    );
    expect(waitEditor.props('delay')).toBe(720);
    expect(waitEditor.props('unit')).toBe('hours');
    // Opening it keeps the saved time.
    expect(lastEmitted(wrapper)?.event.execution_delay ?? 720).toBe(720);

    waitEditor.vm.$emit('update:delay', 480);
    await nextTick();
    await nextTick();

    const event = lastEmitted(wrapper).event;
    expect(event.execution_delay).toBe(480);
    expect(event.conditions.map(item => item.values)).toEqual([
      ['outgoing'],
      [false],
      [7],
    ]);
    expect(lastEmitted(wrapper).wait).toBe('customer_unresponsive');
  });

  it('tells that a new time only applies once published, outside a draft', async () => {
    const hint = '[data-test="wait-published-hint"]';
    const draft = mountForm(savedUnresponsive(), { ...FLOW, status: 'draft' });
    const active = mountForm(savedUnresponsive(), {
      ...FLOW,
      status: 'active',
    });
    await flushPromises();

    expect(draft.find(hint).exists()).toBe(false);
    expect(active.find(hint).text()).toContain('after you publish');
  });

  it('keeps the saved time read-only when the account has the waits turned off', async () => {
    const wrapper = mountForm(savedUnresponsive(720), FLOW, {
      disabledFeatures: ['delayed_automations'],
    });
    await flushPromises();
    await nextTick();

    const waitEditor = wrapper.findComponent(AutomationWaitCondition);
    expect(waitEditor.props('delay')).toBe(720);
    expect(waitEditor.props('delayReadOnly')).toBe(true);
    expect(wrapper.find('[data-test="wait-delay-locked"]').exists()).toBe(true);
    expect(lastEmitted(wrapper)?.event.execution_delay ?? 720).toBe(720);
  });

  it('opens a new wait gatilho on the wait editor with its own wait', async () => {
    const wrapper = mountForm({
      type: 'event',
      wait: 'agent_unresponsive',
      event: { event_name: 'message_created', conditions: [] },
    });
    await flushPromises();
    await nextTick();

    expect(wrapper.findComponent(AutomationWaitCondition).exists()).toBe(true);
    const event = lastEmitted(wrapper)?.event;
    expect(event.event_name).toBe('message_created');
    expect(event.execution_delay).toBeGreaterThan(0);
    expect(
      event.conditions.find(item => item.attribute_key === 'message_type')
        .values
    ).toEqual(['incoming']);
  });
});
