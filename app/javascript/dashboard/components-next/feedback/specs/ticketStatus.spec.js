import { ticketStatusBadgeClass, ticketStatusLabel } from '../ticketStatus';

const t = key => key;

describe('ticketStatus', () => {
  it('shows the approval state of a ticket that was not sent', () => {
    expect(ticketStatusLabel({ approval_status: 'pending' }, t)).toBe(
      'MEUS_TICKETS.STATUS.PENDING_APPROVAL'
    );
    expect(ticketStatusLabel({ approval_status: 'rejected' }, t)).toBe(
      'MEUS_TICKETS.STATUS.REJECTED'
    );
    expect(ticketStatusBadgeClass({ approval_status: 'pending' })).toContain(
      'amber'
    );
  });

  it('shows the ClickUp status once the ticket was sent', () => {
    const ticket = {
      approval_status: 'approved',
      clickup_status_name: 'em análise',
    };
    expect(ticketStatusLabel(ticket, t)).toBe('em análise');
    expect(ticketStatusBadgeClass(ticket)).toContain('blue');
    expect(ticketStatusLabel({ approval_status: 'not_required' }, t)).toBe(
      'MEUS_TICKETS.STATUS.PENDING_SYNC'
    );
  });
});
