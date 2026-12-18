# Learns from a correction (T13), after the answer: the rule becomes a memory
# (`origin: correction`) the teammate uses in the next conversations. On
# Padrão, a correction about how to do a task also becomes a new version of
# the teammate's clinic skill. Auris skills never change this way. Patient
# data, keys and passwords are never kept (VirtualClinic::ContentGuard); a
# refused correction only goes to the audit trail.
class VirtualClinic::CorrectionLearner
  def initialize(answer)
    @answer = answer
    @thread = answer.thread
    @account = @thread.account
  end

  def perform
    question = @thread.messages.user.where(id: ...@answer.id).last
    previous = @thread.messages.assistant.done.where(id: ...question.id).last if question
    return unless previous

    found = VirtualClinic::CorrectionDetector.new(@account).detect(previous: previous.content, correction: question.content)
    learn(found) if found
  end

  private

  def learn(found)
    memory = build_memory(found)
    return refuse(found, memory.errors.full_messages) unless memory.save

    audit('memory_saved', memory, rule: found[:rule], origin: 'correction')
    improve_skill(found[:rule]) if found[:kind] == 'tarefa' && VirtualClinic::Plan.allows?(@account, 'clinic_skills')
  end

  def build_memory(found)
    preference = found[:kind] == 'preferencia'
    VirtualClinicMemory.new(account: @account, text: found[:rule].truncate(VirtualClinicMemory::MAX_LENGTH),
                            scope: preference ? :user : :clinic, user: @thread.user, created_by: @thread.user,
                            origin: :correction, agent_key: @thread.agent_key)
  end

  # The first clinic skill of this teammate gets the rule, as a new version.
  def improve_skill(rule)
    skill = VirtualClinic::Persona.find!(@thread.agent_key, account: @account).skills.find(&:clinic?)
    return unless skill

    skill.instructions = "#{skill.instructions}\n- #{rule}".strip
    skill.updated_by = @thread.user
    return audit('skill_refused', skill, errors: skill.errors.full_messages, refused: true) unless skill.save

    audit('skill_corrected', skill, rule: rule, version: skill.version)
  end

  # The refused text is not kept: it may hold patient data.
  def refuse(_found, errors)
    audit('memory_refused', nil, errors: errors, origin: 'correction', refused: true)
  end

  def audit(action, subject, refused: false, **details)
    VirtualClinic::Audit.log(account: @account, action: action, subject: subject, user: @thread.user, agent_key: @thread.agent_key,
                             details: details, refused: refused)
  end
end
