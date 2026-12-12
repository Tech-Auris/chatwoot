require 'rails_helper'

RSpec.describe ReportsCache do
  let(:enabled_env) { { 'REPORTS_CACHE_TTL_SECONDS' => '1' } }
  let(:args) { { kind: :home, endpoint: 'home', account_id: 1, scope: { inbox_ids: [1, 2] }, params: { since: 10 } } }

  before { described_class.store.clear }

  def fetch(overrides = {}, &)
    described_class.fetch(**args, **overrides, &)
  end

  it 'is off by default in tests' do
    calls = 0
    2.times { fetch { calls += 1 } }

    expect(calls).to eq(2)
  end

  it 'is off when REPORTS_CACHE_TTL_SECONDS is 0' do
    with_modified_env('REPORTS_CACHE_TTL_SECONDS' => '0') do
      expect(described_class.ttl_for(:home)).to eq(0)
    end
  end

  it 'reads the TTL of each kind from its own env var' do
    with_modified_env(enabled_env.merge('REPORTS_CACHE_TTL_SECONDS_LIVE' => '30')) do
      expect(described_class.ttl_for(:live)).to eq(30)
      expect(described_class.ttl_for(:home)).to eq(300)
    end
  end

  context 'when enabled' do
    around { |example| with_modified_env(enabled_env) { example.run } }

    it 'computes once for the same key' do
      calls = 0
      values = Array.new(2) { fetch { { 'n' => calls += 1 } } }

      expect(calls).to eq(1)
      expect(values).to all(eq('n' => 1))
    end

    it 'keeps different caixas, params and accounts apart' do
      first = fetch { 'a' }

      expect(first).to eq('a')
      expect(fetch(scope: { inbox_ids: [1] }) { 'b' }).to eq('b')
      expect(fetch(params: { since: 20 }) { 'c' }).to eq('c')
      expect(fetch(account_id: 2) { 'd' }).to eq('d')
    end

    it 'counts hits and misses of the day' do
      2.times { fetch { 'a' } }

      expect(described_class.stats).to include('home:miss' => '1', 'home:hit' => '1')
    end

    it 'waits for the request already computing the key' do
      cache = described_class.new(ttl: 300, endpoint: 'home', account_id: 1, key: 'k')
      described_class.redis { |conn| conn.set('reports_cache:lock:k', '1') }
      allow(cache).to receive(:sleep) { described_class.store.write('k', 'computed by the other') }

      expect(cache.fetch { 'mine' }).to eq('computed by the other')
    end

    it 'computes on its own when the other request takes too long' do
      stub_const('ReportsCache::WAIT_TIMEOUT', 0.seconds)
      cache = described_class.new(ttl: 300, endpoint: 'home', account_id: 1, key: 'k')
      described_class.redis { |conn| conn.set('reports_cache:lock:k', '1') }

      expect(cache.fetch { 'mine' }).to eq('mine')
    end

    it 'floors timestamps to the TTL' do
      expect(described_class.round_time('1000', :home)).to eq(900)
      expect(described_class.round_time(nil, :home)).to be_nil
    end
  end

  it 'keeps timestamps when off' do
    expect(described_class.round_time('1000', :home)).to eq(1000)
  end

  it 'tells an ended period from one that includes now' do
    expect(described_class.period_kind(1.day.ago.to_i.to_s)).to eq(:closed_period)
    expect(described_class.period_kind(1.day.from_now.to_i.to_s)).to eq(:open_period)
  end

  it 'shares the report scope among administrators and managers only' do
    account = create(:account)
    admin = create(:user, account: account, role: :administrator)
    agent = create(:user, account: account, role: :agent)

    expect(described_class.report_scope(admin.account_users.first)).to eq('account')
    expect(described_class.report_scope(agent.account_users.first)).to eq("account_user:#{agent.account_users.first.id}")
  end
end
