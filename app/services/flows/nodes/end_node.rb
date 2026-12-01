# Encerrar: optional last message and resolve; the AI goes back to what it was. "Encerrar
# com erro" ends the run as an error (with its reason), so it shows as Erro in the Execuções.
class Flows::Nodes::EndNode < Flows::Nodes::BaseNode
  def enter
    send_text(data['message']) if data['message'].present?
    return finish(data['resolve'].present? ? :closed_resolved : :closed) if data['error'].blank?

    log('end_error', message: render(data['error_message']).to_s.truncate(300))
    finish(:ended_with_error)
  end
end
