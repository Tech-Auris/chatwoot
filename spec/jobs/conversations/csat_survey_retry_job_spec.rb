require 'rails_helper'

RSpec.describe Conversations::CsatSurveyRetryJob do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, csat_survey_enabled: true) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, status: :resolved) }

  it 'enqueues on the default queue' do
    expect { described_class.perform_later(conversation) }.to have_enqueued_job(described_class).on_queue('default')
  end

  it 'runs the survey service for the conversation' do
    service = instance_double(CsatSurveyService, perform: nil)
    allow(CsatSurveyService).to receive(:new).with(conversation: conversation).and_return(service)

    described_class.perform_now(conversation)

    expect(service).to have_received(:perform)
  end
end
