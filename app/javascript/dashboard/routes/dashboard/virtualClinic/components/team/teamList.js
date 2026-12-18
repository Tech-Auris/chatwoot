// The rows of the Auris Agents Equipe list, from the AI team config, the
// people of the account and the internal chat channels. Each row:
// `{ id, kind: agent|person|channel, name, title, preview, lastAt, unread,
// active, ... }`, `lastAt` in seconds (0 = no conversation yet).

const firstName = name => (name || '').split(' ')[0];

const agentRows = (members, alertCounts, route) =>
  members
    .filter(member => member.chat_access)
    .map(member => ({
      id: `agent-${member.persona}`,
      kind: 'agent',
      member,
      name: member.name,
      title: member.title || '',
      preview: member.last_message?.preview || '',
      lastAt: member.last_message?.created_at || 0,
      unread: (member.unread_count || 0) + (alertCounts[member.persona] || 0),
      active:
        route.name === 'internal_chat_ai' &&
        route.params.persona === member.persona,
    }));

const peerOf = (channel, currentUserId) =>
  (channel.members || []).find(member => member.user_id !== currentUserId);

// Everyone but you and the AI user (Clara stands for it), with their direct
// message when there is one. No job title: the name of the access profile.
const personRows = (people, channels, currentUserId, activeId) => {
  const dms = {};
  channels
    .filter(channel => channel.channel_type === 'dm' && !channel.hidden)
    .forEach(channel => {
      const peer = peerOf(channel, currentUserId);
      if (peer) dms[peer.user_id] = channel;
    });
  return people
    .filter(person => !person.is_ai_user && person.id !== currentUserId)
    .map(person => {
      const channel = dms[person.id] || null;
      return {
        id: `person-${person.id}`,
        kind: 'person',
        person,
        channel,
        name: person.name,
        title: person.title || person.access_profile_name || '',
        preview: channel?.last_message?.preview || '',
        lastAt: channel?.last_message?.created_at || 0,
        unread: channel?.unread_count || 0,
        active: !!channel && channel.id === activeId,
      };
    });
};

// Channels show who wrote the last message ("Ana: ...").
const channelRows = (channels, activeId) =>
  channels
    .filter(
      channel => channel.channel_type !== 'dm' && channel.status !== 'archived'
    )
    .map(channel => {
      const last = channel.last_message;
      return {
        id: `channel-${channel.id}`,
        kind: 'channel',
        channel,
        name: `#${channel.name}`,
        title: '',
        private: channel.channel_type === 'private_channel',
        favorited: !!channel.favorited,
        preview: last
          ? [firstName(last.sender_name), last.preview]
              .filter(Boolean)
              .join(': ')
          : '',
        lastAt: last?.created_at || 0,
        unread: channel.muted ? 0 : channel.unread_count || 0,
        active: channel.id === activeId,
      };
    });

// Most recent first; who has no conversation yet goes last, by name.
const byActivity = (a, b) =>
  b.lastAt - a.lastAt || a.name.localeCompare(b.name);

export function teamItems({
  members,
  people,
  channels,
  currentUserId,
  alertCounts,
  route,
}) {
  const activeId = Number(route.params.channelId) || null;
  return [
    ...agentRows(members, alertCounts, route),
    ...personRows(people, channels, currentUserId, activeId),
    ...channelRows(channels, activeId),
  ].sort(byActivity);
}

export const splitByUnread = items => ({
  unread: items.filter(item => item.unread > 0),
  rest: items.filter(item => !item.unread),
});

const normalize = text =>
  (text || '')
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .toLowerCase();

export const matchesSearch = (item, query) => {
  const wanted = normalize(query.trim());
  return !wanted || normalize(`${item.name} ${item.title}`).includes(wanted);
};

// "10:14" today, "Ontem" yesterday, "17 dez." before.
export function timeLabel(seconds, t, now = new Date()) {
  const date = new Date(seconds * 1000);
  if (date.toDateString() === now.toDateString()) {
    return date.toLocaleTimeString(undefined, {
      hour: '2-digit',
      minute: '2-digit',
    });
  }
  const yesterday = new Date(now);
  yesterday.setDate(now.getDate() - 1);
  if (date.toDateString() === yesterday.toDateString()) {
    return t('VIRTUAL_CLINIC.TEAM.YESTERDAY');
  }
  return date.toLocaleDateString(undefined, { day: 'numeric', month: 'short' });
}
