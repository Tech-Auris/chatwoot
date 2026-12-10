// Status shown for a ticket in Meus Tickets and on its detail modal. A
// ticket waiting for approval or rejected never reached ClickUp, so its
// approval state wins over the (empty) ClickUp status.
export const ticketStatusLabel = (ticket, t) => {
  if (ticket?.approval_status === 'pending')
    return t('MEUS_TICKETS.STATUS.PENDING_APPROVAL');
  if (ticket?.approval_status === 'rejected')
    return t('MEUS_TICKETS.STATUS.REJECTED');
  return ticket?.clickup_status_name || t('MEUS_TICKETS.STATUS.PENDING_SYNC');
};

export const ticketStatusBadgeClass = ticket => {
  if (ticket?.approval_status === 'pending')
    return 'bg-n-amber-3 text-n-amber-11';
  if (ticket?.approval_status === 'rejected')
    return 'bg-n-ruby-3 text-n-ruby-11';
  const slug = (ticket?.clickup_status_name || '').toLowerCase();
  if (slug === 'encerrado') return 'bg-n-teal-3 text-n-teal-11';
  if (['em análise', 'em analise'].includes(slug))
    return 'bg-n-blue-3 text-n-blue-11';
  return 'bg-n-slate-3 text-n-slate-11';
};
