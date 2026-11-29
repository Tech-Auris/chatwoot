# Encerrar: optional last message and resolve; the AI goes back to what it was.
class Flows::Nodes::EndNode < Flows::Nodes::BaseNode
  def enter
    send_text(data['message']) if data['message'].present?
    finish(data['resolve'].present? ? :closed_resolved : :closed)
  end
end
