// Wall-clock durations as the team says them: 45s, 31min, 13h34min, 2d 3h.
export const humanDuration = seconds => {
  const total = Math.max(Math.round(seconds), 0);
  const days = Math.floor(total / 86400);
  const hours = Math.floor((total % 86400) / 3600);
  const minutes = Math.floor((total % 3600) / 60);
  if (days) return `${days}d ${hours}h`;
  if (hours) return `${hours}h${String(minutes).padStart(2, '0')}min`;
  if (minutes) return `${minutes}min`;
  return `${total}s`;
};

export const percentOf = (part, total) =>
  total ? `${Math.round((part / total) * 100)}%` : '0%';
