# Revenue of each campaign source (Meta ad, trackable link) in a period, the same in Marketing ›
# Analytics and in the funnel's campaign breakdown: what the patients of the ad paid in the period
# (Reports::RealRevenueService) plus, for each attendance of the period without a payment, its value
# as before (Funnel::AttendanceRevenue: realized, else expected, else the average ticket), counted
# in `estimated_attendance_count`. Empty when the account does not calculate revenue.
class Reports::CampaignRevenue
  # The revenue fields of a row without attendances nor payments.
  EMPTY = { revenue_cents: 0, estimated_attendance_count: 0, revenue_source: nil }.freeze
  SOURCE_ID_SQL = "conversations.additional_attributes -> 'campaign_referral' ->> 'source_id'".freeze

  pattr_initialize [:account!, { range: nil }]

  # attended_by_source: { source_id => conversation ids that reached the attendance in the period }
  # → { source_id => { revenue_cents:, estimated_attendance_count:, revenue_source: } }
  def by_source(attended_by_source)
    return {} unless account.revenue_tracking?

    (attended_by_source.keys | real_by_source.keys).index_with do |source_id|
      entry(attended_by_source.fetch(source_id, []).to_a.uniq, real_by_source.fetch(source_id, {}))
    end
  end

  private

  def entry(attended_ids, real)
    estimated_ids = attended_ids - real.keys
    estimated_cents = estimated_ids.sum { |conversation_id| attendance_revenue[conversation_id] || 0 }
    {
      revenue_cents: real.values.sum + estimated_cents,
      estimated_attendance_count: estimated_ids.size,
      revenue_source: revenue_source(real.any?, estimated_ids.any?)
    }
  end

  def revenue_source(real, estimated)
    return 'mixed' if real && estimated
    return 'real' if real

    'estimated' if estimated
  end

  def real_by_source
    @real_by_source ||= begin
      real = Reports::RealRevenueService.new(account: account, range: range).by_conversation
      account.conversations.where(id: real.keys).where("#{SOURCE_ID_SQL} IS NOT NULL")
             .pluck(:id, Arel.sql(SOURCE_ID_SQL))
             .each_with_object(Hash.new { |hash, key| hash[key] = {} }) { |(id, source_id), acc| acc[source_id][id] = real[id] }
    end
  end

  def attendance_revenue
    @attendance_revenue ||= Funnel::AttendanceRevenue.new(account: account, range: range).by_conversation
  end
end
