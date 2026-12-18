import { describe, it, expect } from 'vitest';
import {
  teamItems,
  splitByUnread,
  matchesSearch,
  timeLabel,
} from '../components/team/teamList';

const now = Math.floor(Date.now() / 1000);
const members = [
  {
    persona: 'secretary',
    name: 'Clara',
    title: 'Recepção',
    chat_access: true,
    unread_count: 0,
    last_message: { preview: '3 faltas hoje.', created_at: now - 60 },
  },
  {
    persona: 'manager',
    name: 'Helena',
    title: 'Gerente',
    chat_access: true,
    unread_count: 1,
    last_message: { preview: 'Fechei o caixa.', created_at: now - 10 },
  },
  { persona: 'marketing', name: 'Luciano', chat_access: false },
];
const people = [
  { id: 1, name: 'Eu Mesmo' },
  { id: 2, name: 'Ana Teste', title: 'Recepção' },
  { id: 3, name: 'Bruno Exemplo', access_profile_name: 'Financeiro' },
  { id: 9, name: 'IA | Auris', is_ai_user: true },
];
const channels = [
  {
    id: 50,
    channel_type: 'dm',
    members: [{ user_id: 1 }, { user_id: 2 }],
    unread_count: 2,
    last_message: { preview: 'Ok, confirmo.', created_at: now - 30 },
  },
  {
    id: 60,
    channel_type: 'public_channel',
    name: 'recepcao',
    unread_count: 0,
    last_message: {
      sender_name: 'Ana Teste',
      preview: 'a sala 2 está livre',
      created_at: now - 300,
    },
  },
  { id: 61, channel_type: 'public_channel', name: 'velho', status: 'archived' },
];
const items = (route = { name: 'internal_chat_home', params: {} }) =>
  teamItems({
    members,
    people,
    channels,
    currentUserId: 1,
    alertCounts: { secretary: 2 },
    route,
  });

describe('teamList', () => {
  it('puts people, AI teammates and channels in one list, most recent first', () => {
    expect(items().map(item => item.name)).toEqual([
      'Helena',
      'Ana Teste',
      'Clara',
      '#recepcao',
      'Bruno Exemplo',
    ]);
  });

  it('leaves out teammates the profile cannot talk to, you and the AI user', () => {
    const names = items().map(item => item.name);
    expect(names).not.toContain('Luciano');
    expect(names).not.toContain('Eu Mesmo');
    expect(names).not.toContain('IA | Auris');
  });

  it('shows the job, or the access profile of a person without one', () => {
    const byName = Object.fromEntries(items().map(i => [i.name, i]));
    expect(byName.Clara.title).toBe('Recepção');
    expect(byName['Bruno Exemplo'].title).toBe('Financeiro');
    expect(byName['#recepcao'].preview).toBe('Ana: a sala 2 está livre');
  });

  it('counts the open alerts of a teammate as unread', () => {
    const byName = Object.fromEntries(items().map(i => [i.name, i]));
    expect(byName.Clara.unread).toBe(2);
    expect(byName['Ana Teste'].unread).toBe(2);
  });

  it('splits unread from the rest and searches name and job', () => {
    const { unread, rest } = splitByUnread(items());
    expect(unread.map(i => i.name)).toEqual(['Helena', 'Ana Teste', 'Clara']);
    expect(rest.map(i => i.name)).toEqual(['#recepcao', 'Bruno Exemplo']);
    expect(items().filter(i => matchesSearch(i, 'recepcao')).length).toBe(3);
  });

  it('marks the open teammate or channel', () => {
    const route = { name: 'internal_chat_ai', params: { persona: 'manager' } };
    expect(items(route).find(i => i.active).name).toBe('Helena');
  });

  it('writes the time of today, yesterday and older', () => {
    const t = key => key;
    const today = new Date(2026, 11, 18, 10, 14);
    const seconds = date => date.getTime() / 1000;
    expect(timeLabel(seconds(new Date(2026, 11, 18, 9, 5)), t, today)).toMatch(
      /09.05/
    );
    expect(timeLabel(seconds(new Date(2026, 11, 17, 9)), t, today)).toBe(
      'VIRTUAL_CLINIC.TEAM.YESTERDAY'
    );
  });
});
