import {
  TRIGGER_GROUPS,
  applyTriggerItem,
  triggerEntry,
  waitKey,
} from '../triggerCatalog';

const item = key =>
  TRIGGER_GROUPS.flatMap(group => group.items).find(entry => entry.key === key);

describe('triggerCatalog', () => {
  it('finds the group and event of a flow trigger', () => {
    const entry = triggerEntry({
      type: 'event',
      event: { event_name: 'conversation_created' },
    });
    expect([entry.group.key, entry.item.key]).toEqual([
      'attendance',
      'conversation_created',
    ]);
    expect(triggerEntry({ type: 'scheduled' }).group.key).toBe('schedule');
    expect(triggerEntry({ type: 'event', event: { event_name: 'x' } })).toBe(
      null
    );
  });

  it('starts another event over and keeps the same one as it is', () => {
    const current = {
      type: 'event',
      inbox_ids: [1],
      event: {
        event_name: 'conversation_created',
        conditions: [{ attribute_key: 'status' }],
      },
    };
    expect(applyTriggerItem(current, item('message_created'))).toEqual({
      type: 'event',
      inbox_ids: [1],
      event: {
        event_name: 'message_created',
        conditions: [],
        execution_delay: null,
        execution_delay_trigger: null,
      },
    });
    expect(applyTriggerItem(current, item('conversation_created'))).toEqual(
      current
    );
    expect(applyTriggerItem(current, item('scheduled')).type).toBe('scheduled');
  });

  it('tells the waits apart, also in a rule saved without the wait key', () => {
    const picked = applyTriggerItem(
      { type: 'manual' },
      item('customer_unresponsive')
    );
    expect(picked.wait).toBe('customer_unresponsive');
    expect(triggerEntry(picked).item.key).toBe('customer_unresponsive');
    // Picking an event that runs right away drops the wait.
    expect(applyTriggerItem(picked, item('message_created')).wait).toBe(
      undefined
    );

    const migrated = {
      type: 'event',
      event: {
        event_name: 'message_created',
        execution_delay: 60,
        conditions: [{ attribute_key: 'message_type', values: ['incoming'] }],
      },
    };
    expect(waitKey(migrated)).toBe('agent_unresponsive');
    expect(
      waitKey({
        type: 'event',
        event: {
          event_name: 'conversation_updated',
          execution_delay: 60,
          execution_delay_trigger: 'inactivity',
        },
      })
    ).toBe('conversation_inactive');
    expect(
      waitKey({
        type: 'event',
        event: { event_name: 'appointment_upcoming', execution_delay: 120 },
      })
    ).toBe(null);
  });

  it('marks the systems still to come', () => {
    expect(
      TRIGGER_GROUPS.filter(group => group.soon).map(group => group.key)
    ).toEqual(['erp', 'virtual_clinic']);
  });
});
