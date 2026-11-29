# The default "Atendimento" flow every account gets with the flow builder: the
# contact starts an attendance in an inbox the Secretária serves → Secretária
# Auris. Untouched it reproduces today's behaviour (the shortcut in
# Flows::StartService never touches the AI); paused, the account goes back to
# having no flow at all. Idempotent: turning the flag off and on again keeps the one there is.
class Flows::DefaultAttendanceSeeder
  SECRETARY_NODE_ID = 'n_secretary'.freeze

  def initialize(account)
    @account = account
  end

  def perform
    existing = @account.flows.find_by(system_key: Flow::DEFAULT_ATTENDANCE)
    return existing if existing

    flow = I18n.with_locale(locale) { build_flow }
    flow.save!
    Flows::PublishService.new(flow).perform
    flow.update!(status: :active)
    flow
  rescue ActiveRecord::RecordNotUnique
    @account.flows.find_by(system_key: Flow::DEFAULT_ATTENDANCE)
  end

  private

  def build_flow
    @account.flows.new(
      system_key: Flow::DEFAULT_ATTENDANCE, name: I18n.t('flows.default_attendance.name'),
      description: I18n.t('flows.default_attendance.description'),
      trigger: Flow::DEFAULT_TRIGGER.merge('type' => 'conversation_started', 'inbox_scope' => 'secretary'),
      draft_graph: graph
    )
  end

  def graph
    empty = Flow.empty_graph
    secretary = { 'id' => SECRETARY_NODE_ID, 'type' => 'secretary', 'position' => { 'x' => 320, 'y' => 0 },
                  'data' => { 'name' => I18n.t('flows.default_attendance.secretary_name'), 'message' => '', 'note' => '' } }
    empty.merge('nodes' => empty['nodes'] + [secretary],
                'edges' => [{ 'id' => 'e_start_secretary', 'source' => 'start', 'sourceHandle' => 'out', 'target' => SECRETARY_NODE_ID }])
  end

  def locale
    locale = @account.locale.presence
    I18n.available_locales.map(&:to_s).include?(locale) ? locale : I18n.default_locale
  end
end
