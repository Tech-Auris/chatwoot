# The FUP reads the loss reasons to classify a lead it gives up on: each
# reason says when it applies (`ai_context`) and one of them is the fallback
# when nothing fits (`ai_fallback`). The list is global, so the text below is
# the starting point for every account; Super Admin edits it.
class AddAiContextToLossReasons < ActiveRecord::Migration[7.1]
  FALLBACK = 'Não atende necessidade'.freeze

  CONTEXTS = {
    'Achou caro' => 'O paciente diz que o valor está alto ou fora do orçamento, pediu desconto e não aceitou a proposta.',
    'Busca convênio' => 'O paciente quer usar um plano de saúde ou convênio que a clínica não atende.',
    'Não quer pagar antecipado' => 'O paciente recusa pagar sinal, pré-pagamento ou qualquer valor antes da consulta.',
    'Sem prazo para decisão' => 'O paciente adiou sem data para retomar: "vou pensar", "depois te aviso", "agora não".',
    'Não é o decisor' => 'A decisão depende de outra pessoa (cônjuge, pais, empresa) e o paciente não voltou com a resposta.',
    'Fora da área de atendimento' => 'O paciente mora longe, não consegue se deslocar ou procura atendimento em outra cidade.',
    'Agenda indisponível' => 'Nenhum horário oferecido serve para o paciente e ele não aceitou as alternativas.',
    'Não atende necessidade' => 'O serviço não resolve o que o paciente procura, ou a desistência não se encaixa em nenhum outro motivo.',
    'Trocou de interesse' => 'O paciente fechou com outro profissional ou clínica, ou mudou de ideia sobre o tratamento.',
    'Pediu para não receber mensagens' => 'O paciente pediu para parar de receber mensagens ou contato da clínica.'
  }.freeze

  def up
    add_column :loss_reasons, :ai_context, :text
    add_column :loss_reasons, :ai_fallback, :boolean, default: false, null: false
    add_index :loss_reasons, :ai_fallback, unique: true, where: 'ai_fallback'

    LossReason.reset_column_information
    CONTEXTS.each { |name, context| LossReason.where(name: name).update_all(ai_context: context) } # rubocop:disable Rails/SkipsModelValidations
    LossReason.where(name: FALLBACK).update_all(ai_fallback: true) # rubocop:disable Rails/SkipsModelValidations
  end

  def down
    remove_index :loss_reasons, :ai_fallback
    remove_column :loss_reasons, :ai_fallback
    remove_column :loss_reasons, :ai_context
  end
end
