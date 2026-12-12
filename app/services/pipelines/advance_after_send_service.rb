# "Depois de enviar, mover para a próxima etapa": once a post-sale message
# goes out, the contact moves from the stage of the rule to the next open
# stage of the pipeline (in the configured order). Entering it fires
# "Funil atualizado", so the next stage's rule schedules the next message.
# On the last stage before Ganho, or if something else already moved the
# contact, nothing changes.
class Pipelines::AdvanceAfterSendService
  pattr_initialize [:stage!, :contact!]

  def perform
    entry = stage.entries.open_entries.find_by(contact_id: contact.id)
    next_stage = stage.pipeline.stages.open.where('position > ?', stage.position).first
    return if entry.nil? || next_stage.nil?

    Pipelines::MoveEntryService.new(entry: entry, stage: next_stage, source: 'automation', reason: reason).perform
  rescue CustomExceptions::Pipeline => e
    Rails.logger.warn("Pipeline entry of contact #{contact.id} not advanced after send: #{e.message}")
  end

  private

  def reason
    I18n.t('pipelines.events.advanced_after_message', locale: stage.pipeline.account.locale.presence || I18n.default_locale)
  end
end
