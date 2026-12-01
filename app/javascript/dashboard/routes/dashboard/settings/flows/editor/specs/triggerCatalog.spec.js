import {
  TRIGGER_GROUPS,
  applyTriggerItem,
  triggerEntry,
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

  it('switches the type and keeps the other settings of an event', () => {
    const current = {
      type: 'event',
      inbox_ids: [1],
      event: { event_name: 'conversation_created', execution_delay: 60 },
    };
    expect(applyTriggerItem(current, item('message_created'))).toEqual({
      type: 'event',
      inbox_ids: [1],
      event: { event_name: 'message_created', execution_delay: 60 },
    });
    expect(applyTriggerItem(current, item('scheduled')).type).toBe('scheduled');
  });

  it('marks the systems still to come', () => {
    expect(
      TRIGGER_GROUPS.filter(group => group.soon).map(group => group.key)
    ).toEqual(['erp', 'virtual_clinic']);
  });
});
