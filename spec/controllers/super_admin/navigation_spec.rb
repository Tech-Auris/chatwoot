require 'rails_helper'

RSpec.describe 'Super Admin sidebar', type: :request do
  let(:super_admin) { create(:super_admin) }

  before { sign_in(super_admin, scope: :super_admin) }

  it 'groups account statuses, funnel stages, loss reasons and procedure categories under Operations and hides agent bots and platform apps' do
    get '/super_admin/funnel_stages'

    sidebar = Nokogiri::HTML(response.body).at('#super-admin-sidebar')
    operations = sidebar.css('details').find { |d| d.at('summary').text.strip == 'Operations' }
    expect(operations['open']).not_to be_nil
    expect(operations.css('ul a').map { |a| a.text.strip }).to include('Account statuses', 'Funnel Stages', 'Loss Reasons', 'Procedure Category')

    top_level = sidebar.css('ul.my-4 > li > a').map { |a| a.text.strip }
    expect(top_level).to include('Accounts')
    expect(top_level).not_to include('Agent Bots', 'Platform Apps', 'Funnel Stages', 'Loss Reasons', 'Account statuses',
                                     'Procedure Category Kinds')
  end
end
