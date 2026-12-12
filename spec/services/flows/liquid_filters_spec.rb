require 'rails_helper'

RSpec.describe Flows::LiquidFilters do
  let(:account) { create(:account, locale: 'en') }
  let(:contact) { create(:contact, account: account, name: 'Ana', phone_number: '+5511988887777', email: 'Ana@Clinica.com') }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:flow) { create(:flow, account: account) }
  let(:execution) do
    flow.update!(published_version: flow.versions.create!(number: 1, graph: flow.draft_graph, trigger: flow.trigger, settings: flow.settings))
    FlowExecution.create!(account: account, flow: flow, flow_version: flow.published_version, conversation: conversation, contact: contact,
                          started_by: 'manual', started_at: Time.current, context: {})
  end

  def render(template) = Flows::Text.render(template, execution)

  it 'moves and shows dates in the account time zone' do
    account.update!(reporting_timezone: 'America/Sao_Paulo')
    travel_to Time.utc(2026, 12, 1, 2, 30) do # 23:30 of Nov 30 in São Paulo
      expect(render("{{ 'now' | date_br }}")).to eq('30/11/2026')
      expect(render("{{ 'now' | add_days: 3 | date_br }}")).to eq('03/12/2026')
      expect(render("{{ '2026-12-10T14:00:00-03:00' | add_hours: -2 | datetime_br }}")).to eq('10/12/2026 12:00')
      expect(render("{{ 'not a date' | add_days: 1 }}")).to eq('not a date')
    end
  end

  it 'keeps digits, hashes like Meta asks and quotes JSON values' do
    expect(render('{{ contact.phone_number | digits }}')).to eq('5511988887777')
    expect(render('{{ contact.email | sha256 }}')).to eq(Digest::SHA256.hexdigest('ana@clinica.com'))
    expect(render('{{ contact.phone_number | digits | sha256 }}')).to eq(Digest::SHA256.hexdigest('5511988887777'))
    expect(render(%q({"nota": {{ 'Disse "oi"' | json }}}))).to eq('{"nota": "Disse \\"oi\\""}')
  end

  it 'reads the account variables as vars, never another account ones' do
    account.flow_variables.create!(key: 'link_agenda', value: 'https://agenda.exemplo')
    create(:account).flow_variables.create!(key: 'segredo', value: 'outra conta')

    expect(render('Agende em {{ vars.link_agenda }}')).to eq('Agende em https://agenda.exemplo')
    expect(render('[{{ vars.segredo }}]')).to eq('[]')
  end
end
