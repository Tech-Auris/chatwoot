# "Histórico de versões" of a field that changes how the secretary behaves
# (see FieldVersionable): the last versions kept, what changed from the chosen
# one to the current value, and going back to it. Going back saves the record
# through its model, so the current validations, caches and ActivityLog apply,
# and the value it replaces becomes the newest version.
class SuperAdmin::FieldVersionsController < SuperAdmin::ApplicationController
  VERSIONABLE_TYPES = %w[AccountPrompt SecretarySpecialScenario SecretaryConfirmation Account].freeze

  FIELD_LABELS = {
    'ai_prompt_system_message' => 'Prompt',
    'situacao' => 'Situação',
    'gatilho' => 'Gatilho',
    'instrucao' => 'Instrução',
    'message_96h' => 'Lembrete 96h',
    'message_72h' => 'Lembrete 72h',
    'message_48h' => 'Lembrete 48h',
    'message' => 'Lembrete 24h',
    'message_hj' => 'Lembrete do dia',
    'message_2h' => 'Lembrete 2h',
    'message_30m' => 'Lembrete 30m',
    'follow_up' => 'Follow-up',
    'ai_config' => 'Configuração da IA'
  }.freeze

  helper_method :field_label, :record_label

  def index
    @record = find_versionable(params[:versionable_type], params[:versionable_id], params[:field])
    @field = params[:field]
    @versions = @record.field_versions.where(field: @field).recent_first.to_a
    @selected = @versions.find { |version| version.id == params[:version_id].to_i } || @versions.first
    @current = @record.public_send(@field)
    @segments = FieldVersions::DiffBuilder.new(@selected.value, @current).segments if @selected
  end

  def restore
    version = FieldVersion.find(params[:id])
    record = find_versionable(version.versionable_type, version.versionable_id, version.field)
    record.guided_form = true if record.respond_to?(:guided_form=)
    record.public_send("#{version.field}=", version.value)

    # rubocop:disable Rails/I18nLocaleTexts
    if record.save
      flash[:notice] = 'Versão restaurada. O texto que estava valendo foi guardado no histórico.'
    else
      flash[:error] = "Não foi possível voltar para esta versão: #{record.errors.full_messages.to_sentence}"
    end
    # rubocop:enable Rails/I18nLocaleTexts
    redirect_to history_path(record, version.field)
  end

  private

  def field_label(field)
    FIELD_LABELS.fetch(field, field)
  end

  def record_label(record)
    case record
    when Account then record.name
    when SecretaryConfirmation then "#{record.account.name} · Confirmação v#{record.versao_workflow.presence || '2'}"
    else "#{record.account.name} · #{record.name}"
    end
  end

  def history_path(record, field)
    super_admin_field_versions_path(versionable_type: record.class.name, versionable_id: record.id, field: field)
  end

  def find_versionable(type, id, field)
    raise ActiveRecord::RecordNotFound unless VERSIONABLE_TYPES.include?(type)

    record = type.constantize.find(id)
    raise ActiveRecord::RecordNotFound unless record.versioned_fields.include?(field)

    record
  end
end
