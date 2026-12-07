import { upcomingOccurrences } from '../recurrenceHelpers';

describe('upcomingOccurrences', () => {
  // Monday, 7 Dec 2026, 09:00.
  const first = new Date(2026, 11, 7, 9, 0);

  it('lists the next mondays at the same time', () => {
    const dates = upcomingOccurrences(
      { frequency: 'weekly', interval: 1, week_days: [1], end_type: 'never' },
      first
    );

    expect(dates.map(d => [d.getMonth(), d.getDate(), d.getHours()])).toEqual([
      [11, 7, 9],
      [11, 14, 9],
      [11, 21, 9],
    ]);
  });

  it('stops at the number of sends of the rule', () => {
    const rule = {
      frequency: 'weekly',
      interval: 1,
      week_days: [1],
      end_type: 'after_count',
      end_count: 2,
    };

    expect(upcomingOccurrences(rule, first)).toHaveLength(2);
  });

  it('follows the 2nd monday of each month', () => {
    const rule = {
      frequency: 'monthly',
      interval: 1,
      monthly_type: 'day_of_week',
      monthly_week: 2,
      monthly_weekday: 1,
      end_type: 'never',
    };

    const dates = upcomingOccurrences(rule, new Date(2026, 11, 14, 21, 30));

    expect(dates.map(d => [d.getMonth(), d.getDate(), d.getHours()])).toEqual([
      [11, 14, 21],
      [0, 11, 21],
      [1, 8, 21],
    ]);
  });
});
