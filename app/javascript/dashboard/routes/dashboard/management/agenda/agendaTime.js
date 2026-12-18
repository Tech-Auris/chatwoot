import { format } from 'date-fns';
import { utcToZonedTime, zonedTimeToUtc } from 'date-fns-tz';

// The native Agenda API takes ISO 8601 with the offset; the screen picks a date
// and a time in the clinic unit's time zone.
export const DEFAULT_TIME_ZONE = 'America/Sao_Paulo';

export const toZonedIso = (date, time, timeZone = DEFAULT_TIME_ZONE) =>
  zonedTimeToUtc(`${date} ${time}`, timeZone).toISOString();

// { date: 'yyyy-MM-dd', time: 'HH:mm' } of an ISO time in the unit's time zone.
export const zonedParts = (iso, timeZone = DEFAULT_TIME_ZONE) => {
  const zoned = utcToZonedTime(new Date(iso), timeZone);
  return { date: format(zoned, 'yyyy-MM-dd'), time: format(zoned, 'HH:mm') };
};

// "HH:mm" of a grid position in minutes from midnight, rounded down to `step`.
export const timeOfMinutes = (minutes, step = 15) => {
  const rounded = Math.max(0, Math.floor(minutes / step) * step);
  const hours = String(Math.floor(rounded / 60)).padStart(2, '0');
  return `${hours}:${String(rounded % 60).padStart(2, '0')}`;
};
