import {
  executionsSummary,
  filterFlows,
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

    it('describes a manual flow, also when the trigger is missing', () => {
      expect(triggerSummary({ type: 'manual' }, t)).toBe(
        'FLOWS.TRIGGER_SUMMARY.MANUAL'
      );
      expect(triggerSummary(null, t)).toBe('FLOWS.TRIGGER_SUMMARY.MANUAL');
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

    it('says when no inbox is selected', () => {
      expect(
        inboxSummary(
          { type: 'keyword', inbox_scope: 'selected', inbox_ids: [] },
          inboxes,
          t
        )
      ).toBe('FLOWS.INBOX_SUMMARY.NONE');
    });

    it('shows a dash for a manual flow', () => {
      expect(inboxSummary({ type: 'manual' }, inboxes, t)).toBe('—');
    });
  });

  describe('executionsSummary', () => {
    it('shows the Secretária count apart', () => {
      const flow = {
        executions_in_progress_count: 12,
        executions_with_secretary_count: 340,
      };
      expect(executionsSummary(flow, t)).toBe(
        '12 · FLOWS.EXECUTIONS.WITH_SECRETARY {"count":340}'
      );
      expect(totalExecutions(flow)).toBe(352);
    });

    it('shows only the flow count when nobody is with the Secretária', () => {
      expect(
        executionsSummary(
          {
            executions_in_progress_count: 3,
            executions_with_secretary_count: 0,
          },
          t
        )
      ).toBe('3');
    });
  });

  describe('sortFlows and filterFlows', () => {
    const flows = [
      { id: 1, name: 'Botox', status: 'active', updated_at: 10 },
      {
        id: 2,
        name: 'Atendimento',
        status: 'active',
        system_key: 'default_attendance',
        updated_at: 1,
      },
      { id: 3, name: 'Confirmação', status: 'draft', updated_at: 30 },
    ];

    it('keeps the system flow first, then the most recently updated', () => {
      expect(sortFlows(flows, 'updated').map(({ id }) => id)).toEqual([
        2, 3, 1,
      ]);
    });

    it('keeps the system flow first, then by name', () => {
      expect(sortFlows(flows, 'name').map(({ id }) => id)).toEqual([2, 1, 3]);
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
});
