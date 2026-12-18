# `mover_no_funil`: moves a conversation to another active funnel stage.
class VirtualClinic::WriteActions::MoveInFunnel < VirtualClinic::WriteActions::Base
  def self.fields
    CONVERSATION.merge('etapa_id' => { 'type' => 'integer', 'description' => 'O id da etapa de destino (veja funil_resumo).' })
  end

  def self.description
    'Propõe mover uma conversa para outra etapa do funil. Só é feito depois que a pessoa aprovar no cartão.'
  end

  def problem
    super || (I18n.t('virtual_clinic.write_actions.errors.stage') if stage.nil?)
  end

  def summary
    I18n.t('virtual_clinic.write_actions.summary.move_in_funnel', stage: stage&.name.to_s)
  end

  def allowed?(account_user)
    super && FeatureAccess.new(account).allows?(account_user, 'module.funnel')
  end

  def execute!(user)
    Funnel::MoveConversationService.new(account: account, conversation_display_id: conversation.display_id, target_stage_id: stage.id,
                                        user: user, source: 'auris_agents').perform
  end

  private

  def stage
    FunnelStage.active.find_by(id: params['etapa_id'])
  end
end
