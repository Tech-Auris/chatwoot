# `buscar_historico` (T12, Padrão): finds something said before in this
# person's own conversations with the AI team, in this account only. Comes
# back as data (VirtualClinic::DataBlock): snippets with the date, who said
# it and a link to that conversation.
class VirtualClinic::SearchHistoryTool < RubyLLM::Tool
  MAX_RESULTS = 10
  SNIPPET = 240

  def initialize(thread:)
    super()
    @thread = thread
  end

  def name
    'buscar_historico'
  end

  def description
    'Procura nas conversas anteriores desta pessoa com a equipe de IA (só dela, só desta clínica). ' \
      'Use quando ela perguntar o que já foi dito ou combinado antes. Devolve trechos com data e link.'
  end

  def params_schema
    { 'type' => 'object',
      'properties' => { 'termo' => { 'type' => 'string', 'description' => 'Palavra ou frase a procurar (mínimo 3 letras).' } },
      'required' => %w[termo] }
  end

  def execute(termo:)
    term = termo.to_s.strip
    return { error: 'Use pelo menos 3 letras.' } if term.length < 3

    found = self.class.search(account: @thread.account, user: @thread.user, term: term, exclude_thread: @thread)
    return 'Nada encontrado nas conversas anteriores.' if found.empty?

    VirtualClinic::DataBlock.wrap(found.map { |message| snippet(message, term) }.join("\n"))
  end

  def self.search(account:, user:, term:, exclude_thread: nil)
    threads = VirtualClinicThread.chat.where(account: account, user: user)
    threads = threads.where.not(id: exclude_thread.id) if exclude_thread
    VirtualClinicMessage.done.where(thread: threads).where('content ILIKE ?', "%#{sanitize_sql_like(term)}%")
                        .includes(:thread).order(created_at: :desc).limit(MAX_RESULTS)
  end

  def self.sanitize_sql_like(term)
    ActiveRecord::Base.sanitize_sql_like(term)
  end

  private

  def snippet(message, term)
    key = message.thread.agent_key
    who = message.user? ? @thread.user.available_name : VirtualClinic::Persona.find!(key, account: @thread.account).name
    "- #{I18n.l(message.created_at.in_time_zone(@thread.account.local_time_zone), format: '%d/%m/%Y %H:%M')} · #{who}: " \
      "#{excerpt(message.content, term)} (#{link(key)})"
  end

  def excerpt(content, term)
    start = [content.downcase.index(term.downcase).to_i - (SNIPPET / 2), 0].max
    text = content[start, SNIPPET].squish
    "#{'…' if start.positive?}#{text}#{'…' if start + SNIPPET < content.length}"
  end

  def link(key)
    "#{ENV.fetch('FRONTEND_URL', '')}/app/accounts/#{@thread.account_id}/virtual-clinic?member=#{key}"
  end
end
