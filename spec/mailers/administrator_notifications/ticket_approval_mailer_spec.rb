require 'rails_helper'
require Rails.root.join 'spec/mailers/administrator_notifications/shared/smtp_config_shared.rb'

RSpec.describe AdministratorNotifications::TicketApprovalMailer do
  include_context 'with smtp config'

  let!(:account) { create(:account) }
  let!(:administrator) { create(:user, :administrator, email: 'admin@example.com', account: account) }
  let!(:manager) { create(:user, email: 'manager@example.com', account: account, role: :manager) }
  let(:agent) { create(:user, email: 'agent@example.com', account: account, role: :agent, name: 'Bruna') }
  let(:ticket) { create(:ticket, account: account, user: agent, approval_status: :pending, relatar_problema: 'Valor <b>errado</b>') }
  let(:mail) { described_class.with(account: account).pending_approval(ticket).deliver_now }

  it 'goes to every approver but the author' do
    expect(mail.to).to contain_exactly(administrator.email, manager.email)
  end

  it 'tells who opened the ticket and links to My Tickets' do
    expect(mail.subject).to include("##{ticket.id}")
    expect(mail.body.encoded).to include('Bruna')
    expect(mail.body.encoded).to include("/app/accounts/#{account.id}/tickets")
    expect(mail.body.encoded).to include('Valor &lt;b&gt;errado&lt;/b&gt;')
  end
end
