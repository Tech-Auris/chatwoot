import {
  groupItems,
  pendingText,
  settingsRouteFor,
  timeAgo,
} from '../readiness';

const t = (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key);

describe('clinic readiness helpers', () => {
  it('groups the pending items by layer, in checklist order', () => {
    const groups = groupItems([
      { key: 'zip_code', layer: 'enrichment', done: false },
      { key: 'units', layer: 'essential', done: true },
      { key: 'procedures', layer: 'operational', done: false },
      { key: 'contact', layer: 'essential', done: false },
    ]);

    expect(groups.map(group => group.layer)).toEqual([
      'essential',
      'operational',
      'enrichment',
    ]);
    expect(groups[0].pending.map(item => item.key)).toEqual(['contact']);
  });

  it('writes what is missing from the server counts', () => {
    expect(
      pendingText(
        {
          key: 'procedures',
          detail: { total: 10, missing: 8, requires_duration: true },
        },
        t
      )
    ).toBe('CLINIC_OVERVIEW.ITEMS.PROCEDURES.PENDING_DURATION {"count":8}');
    expect(pendingText({ key: 'professionals', detail: { total: 0 } }, t)).toBe(
      'CLINIC_OVERVIEW.ITEMS.PROFESSIONALS.NONE'
    );
    expect(
      pendingText(
        {
          key: 'links',
          detail: { procedures_missing: 0, insurers_missing: 3 },
        },
        t
      )
    ).toBe('CLINIC_OVERVIEW.ITEMS.LINKS.INSURERS {"count":3}');
    expect(
      pendingText(
        {
          key: 'identity',
          detail: { problems: [{ field: 'objective', code: 'blank' }] },
        },
        t
      )
    ).toContain('CLINIC_OVERVIEW.IDENTITY_PROBLEMS.BLANK_OBJECTIVE');
  });

  it('opens the clinic settings tab of the item, on the unit when given', () => {
    expect(settingsRouteFor(1, 'business_hours', 7)).toEqual({
      name: 'clinic_settings_index',
      params: { accountId: 1 },
      query: { tab: 'HOURS', unit: 7 },
    });
    expect(settingsRouteFor(1, 'identity').query).toEqual({
      tab: 'ASSISTANT',
    });
  });

  it('says how long ago a change was made', () => {
    const now = 1_000_000;
    expect(timeAgo(now - 60, t, now)).toBe('CLINIC_OVERVIEW.TIME_AGO.NOW');
    expect(timeAgo(now - 9 * 60, t, now)).toBe(
      'CLINIC_OVERVIEW.TIME_AGO.MINUTES {"count":9}'
    );
    expect(timeAgo(now - 30 * 3600, t, now)).toBe(
      'CLINIC_OVERVIEW.TIME_AGO.YESTERDAY'
    );
    expect(timeAgo(now - 3 * 86400, t, now)).toBe(
      'CLINIC_OVERVIEW.TIME_AGO.DAYS {"count":3}'
    );
  });
});
