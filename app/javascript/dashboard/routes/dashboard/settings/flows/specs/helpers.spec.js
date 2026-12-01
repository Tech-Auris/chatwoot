import {
  allTags,
  filterFlows,
  folderContents,
  folderOptions,
  folderPath,
  inboxSummary,
  sortFlows,
  totalExecutions,
  triggerSummary,
} from '../helpers';

const t = (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key);

describe('flows list helpers', () => {
  describe('triggerSummary', () => {
    it('describes a conversation start for every contact', () => {
      expect(
        triggerSummary({ type: 'conversation_started', audience: 'all' }, t)
      ).toBe('FLOWS.TRIGGER_SUMMARY.CONVERSATION_STARTED');
    });

    it('adds the audience when only new contacts enter', () => {
      expect(
        triggerSummary({ type: 'conversation_started', audience: 'new' }, t)
      ).toBe(
        'FLOWS.TRIGGER_SUMMARY.CONVERSATION_STARTED · FLOWS.TRIGGER_SUMMARY.AUDIENCE_NEW'
      );
    });

    it('adds the audience when only returning contacts enter', () => {
      expect(
        triggerSummary(
          { type: 'conversation_started', audience: 'returning' },
          t
        )
      ).toBe(
        'FLOWS.TRIGGER_SUMMARY.CONVERSATION_STARTED · FLOWS.TRIGGER_SUMMARY.AUDIENCE_RETURNING'
      );
    });

    it('lists the keywords', () => {
      expect(
        triggerSummary({ type: 'keyword', keywords: ['botox', 'preço'] }, t)
      ).toBe('FLOWS.TRIGGER_SUMMARY.KEYWORD {"keywords":"botox, preço"}');
    });

    it('names the event and its wait', () => {
      expect(
        triggerSummary(
          {
            type: 'event',
            event: {
              event_name: 'conversation_created',
              execution_delay: 120,
            },
          },
          t
        )
      ).toBe(
        'FLOWS.TRIGGER_SUMMARY.EVENT {"event":"AUTOMATION.EVENTS.CONVERSATION_CREATED"} · FLOWS.TRIGGER_SUMMARY.EVENT_WAIT {"duration":"FLOWS.TRIGGER_SUMMARY.DURATION.HOURS {\\"n\\":2}"}'
      );
    });

    it('reads an inactivity wait and an appointment lead time apart', () => {
      expect(
        triggerSummary(
          {
            type: 'event',
            event: {
              event_name: 'conversation_updated',
              execution_delay: 30,
              execution_delay_trigger: 'inactivity',
            },
          },
          t
        )
      ).toContain('FLOWS.TRIGGER_SUMMARY.EVENT_INACTIVE');
      expect(
        triggerSummary(
          {
            type: 'event',
            event: {
              event_name: 'appointment_upcoming',
              execution_delay: 1440,
            },
          },
          t
        )
      ).toContain('FLOWS.TRIGGER_SUMMARY.EVENT_BEFORE');
    });

    it('names an instant event without a wait', () => {
      expect(
        triggerSummary(
          { type: 'event', event: { event_name: 'message_created' } },
          t
        )
      ).toBe(
        'FLOWS.TRIGGER_SUMMARY.EVENT {"event":"AUTOMATION.EVENTS.MESSAGE_CREATED"}'
      );
    });

    it('describes the pipeline, scheduled and webhook triggers', () => {
      expect(
        triggerSummary(
          { type: 'pipeline_stage', pipeline_stage_ids: [4, 5] },
          t
        )
      ).toBe('FLOWS.TRIGGER_SUMMARY.PIPELINE_STAGE {"count":2}');
      expect(
        triggerSummary(
          { type: 'scheduled', schedule: { time: '09:00', days: [0, 1] } },
          t
        )
      ).toBe(
        'FLOWS.TRIGGER_SUMMARY.SCHEDULED {"days":"FLOW_BLOCKS.SCHEDULE.DAYS.D1, FLOW_BLOCKS.SCHEDULE.DAYS.D0","time":"09:00"}'
      );
      expect(triggerSummary({ type: 'webhook' }, t)).toBe(
        'FLOWS.TRIGGER_SUMMARY.WEBHOOK'
      );
    });

    it('describes a manual flow, and a new one still without gatilho', () => {
      expect(triggerSummary({ type: 'manual' }, t)).toBe(
        'FLOWS.TRIGGER_SUMMARY.MANUAL'
      );
      expect(triggerSummary({ type: null }, t)).toBe(
        'FLOWS.TRIGGER_SUMMARY.NONE'
      );
    });
  });

  describe('inboxSummary', () => {
    const inboxes = [
      { id: 1, name: 'Comercial' },
      { id: 2, name: 'Pós-venda' },
    ];

    it('names the Secretária scope instead of listing inboxes', () => {
      expect(
        inboxSummary(
          { type: 'conversation_started', inbox_scope: 'secretary' },
          inboxes,
          t
        )
      ).toBe('FLOWS.INBOX_SUMMARY.SECRETARY');
    });

    it('lists the selected inboxes by name, skipping deleted ones', () => {
      expect(
        inboxSummary(
          { type: 'keyword', inbox_scope: 'selected', inbox_ids: [2, 1, 9] },
          inboxes,
          t
        )
      ).toBe('Pós-venda, Comercial');
    });

    it('says any inbox when none is selected', () => {
      expect(
        inboxSummary(
          { type: 'keyword', inbox_scope: 'selected', inbox_ids: [] },
          inboxes,
          t
        )
      ).toBe('FLOWS.INBOX_SUMMARY.ANY');
    });

    it('shows a dash for the triggers not started by a message', () => {
      ['manual', 'event', 'pipeline_stage', 'scheduled', 'webhook'].forEach(
        type => expect(inboxSummary({ type }, inboxes, t)).toBe('—')
      );
    });
  });

  describe('totalExecutions', () => {
    it('adds the runs with the Secretária', () => {
      expect(
        totalExecutions({
          executions_in_progress_count: 12,
          executions_with_secretary_count: 340,
        })
      ).toBe(352);
    });
  });

  describe('sortFlows and filterFlows', () => {
    const flows = [
      { id: 1, name: 'Botox', status: 'active', updated_at: 10 },
      { id: 2, name: 'Atendimento', status: 'active', updated_at: 1 },
      { id: 3, name: 'Confirmação', status: 'draft', updated_at: 30 },
    ];

    it('sorts by the most recently updated', () => {
      expect(sortFlows(flows, 'updated').map(({ id }) => id)).toEqual([
        3, 1, 2,
      ]);
    });

    it('sorts by name', () => {
      expect(sortFlows(flows, 'name').map(({ id }) => id)).toEqual([2, 1, 3]);
    });

    it('sorts by creation and by name backwards', () => {
      const dated = [
        { id: 1, name: 'B', created_at: 5 },
        { id: 2, name: 'A', created_at: 9 },
      ];
      expect(sortFlows(dated, 'created').map(({ id }) => id)).toEqual([2, 1]);
      expect(sortFlows(dated, 'name_desc').map(({ id }) => id)).toEqual([1, 2]);
    });

    it('leaves the archived flows out unless asked for', () => {
      const listed = [
        { id: 1, name: 'A', status: 'active' },
        { id: 2, name: 'B', status: 'paused', archived_at: 5 },
      ];
      expect(filterFlows(listed, {}).map(({ id }) => id)).toEqual([1]);
      expect(
        filterFlows(listed, { archived: true }).map(({ id }) => id)
      ).toEqual([1, 2]);
    });

    it('filters by any of the chosen tags and lists every tag once', () => {
      const tagged = [
        { id: 1, name: 'A', tags: ['marketing', 'botox'] },
        { id: 2, name: 'B', tags: ['agenda'] },
        { id: 3, name: 'C' },
      ];
      expect(
        filterFlows(tagged, { tags: ['botox', 'agenda'] }).map(({ id }) => id)
      ).toEqual([1, 2]);
      expect(allTags(tagged)).toEqual(['agenda', 'botox', 'marketing']);
    });

    it('filters by name and status', () => {
      expect(
        filterFlows(flows, { query: 'conf', status: '' }).map(({ id }) => id)
      ).toEqual([3]);
      expect(
        filterFlows(flows, { query: '', status: 'active' }).map(({ id }) => id)
      ).toEqual([1, 2]);
    });
  });

  describe('folders', () => {
    const folders = [
      { id: 1, name: 'Marketing', parent_id: null },
      { id: 2, name: 'Campanhas', parent_id: 1 },
      { id: 3, name: 'Atendimento', parent_id: null },
    ];

    it('builds the breadcrumb from the root down', () => {
      expect(folderPath(folders, 2).map(folder => folder.name)).toEqual([
        'Marketing',
        'Campanhas',
      ]);
      expect(folderPath(folders, null)).toEqual([]);
    });

    it('labels every folder with its path, sorted', () => {
      expect(folderOptions(folders).map(option => option.label)).toEqual([
        'Atendimento',
        'Marketing',
        'Marketing / Campanhas',
      ]);
    });

    it('lists what sits directly inside a folder (null is the root)', () => {
      const flows = [
        { id: 10, folder_id: null },
        { id: 11, folder_id: 1 },
        { id: 12 },
      ];
      const root = folderContents(folders, flows, null);
      expect(root.folders.map(folder => folder.id)).toEqual([1, 3]);
      expect(root.flows.map(flow => flow.id)).toEqual([10, 12]);
      expect(folderContents(folders, flows, 1).flows).toEqual([
        { id: 11, folder_id: 1 },
      ]);
    });
  });
});
