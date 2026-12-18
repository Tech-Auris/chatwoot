# A chart a person pinned to their Auris Agents panel (T14, Padrão). It keeps
# how to ask again (the MCP tools, their arguments and the period relative to
# the day it was pinned), never the numbers: VirtualClinic::PinRefresher runs
# the queries again when the card opens.
class VirtualClinicPin < ApplicationRecord
  MAX_PER_USER = 12

  belongs_to :account
  belongs_to :user

  validates :agent_key, :title, :chart_type, presence: true
  validates :chart_type, inclusion: { in: VirtualClinic::RenderChartTool::TYPES }
  validates :queries, presence: true
  validate :queries_are_read_tools
  validate :within_limit, on: :create

  def as_json(*)
    { id: id, agent_key: agent_key, title: title, chart_type: chart_type, tools: queries.pluck('tool'), created_at: created_at.to_i }
  end

  private

  def queries_are_read_tools
    return if queries.all? { |query| VirtualClinic::ToolPolicy::READ_TOOLS.include?(query['tool']) }

    errors.add(:queries, :invalid)
  end

  def within_limit
    return if account.nil? || account.virtual_clinic_pins.where(user: user).count < MAX_PER_USER

    errors.add(:base, I18n.t('virtual_clinic.pins.errors.limit', max: MAX_PER_USER))
  end
end
