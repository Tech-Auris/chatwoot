# The contacts a "Público" block loads for a run without contact: the chosen Públicos (dynamic
# ones worked out now), narrowed by labels, sorted and limited. Kept in the run as
# [contact_id, público name] entries; `payload` turns a batch of them into what the Webhook
# body reads (`lote.contatos`).
class Flows::AudienceList
  SORTS = { 'last_activity' => { last_activity_at: :desc }, 'created' => { created_at: :desc }, 'name' => { name: :asc } }.freeze

  def self.payload(account, entries)
    contacts = account.contacts.where(id: entries.map(&:first)).includes(:labels).index_by(&:id)
    entries.filter_map do |contact_id, audience|
      contact = contacts[contact_id]
      next if contact.nil?

      { 'id' => contact.id, 'nome' => contact.name, 'telefone' => contact.phone_number, 'email' => contact.email,
        'etiquetas' => contact.labels.map(&:name), 'atributos' => contact.custom_attributes || {}, 'publico' => audience }
    end
  end

  def initialize(account, data)
    @account = account
    @data = data || {}
  end

  def entries
    names = names_by_contact
    ids = ordered(narrowed(names.keys))
    @data['dedupe'] == false ? ids.flat_map { |id| names[id].map { |name| [id, name] } } : ids.map { |id| [id, names[id].first] }
  end

  private

  # Contact id => the names of the chosen Públicos it is in, in the order they were chosen.
  def names_by_contact
    chosen = Array(@data['audience_ids']).map(&:to_i)
    audiences = @account.audiences.where(id: chosen).sort_by { |audience| chosen.index(audience.id) }
    audiences.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |audience, names|
      audience.contacts.limit(Audience::MAX_CONTACTS).pluck(:id).each { |id| names[id] << audience.name }
    end
  end

  def narrowed(ids)
    scope = @account.contacts.where(id: ids)
    only = label_titles('only_label_ids')
    except = label_titles('except_label_ids')
    scope = scope.tagged_with(only, on: :labels, any: true) if only.any?
    scope = scope.tagged_with(except, on: :labels, exclude: true) if except.any?
    scope
  end

  def ordered(scope)
    limit = [@data['limit'].to_i, Audience::MAX_CONTACTS].reject(&:zero?).min
    scope.reorder(SORTS.fetch(@data['sort'].to_s, SORTS['last_activity'])).limit(limit).pluck(:id)
  end

  def label_titles(key)
    @account.labels.where(id: Array(@data[key])).pluck(:title)
  end
end
