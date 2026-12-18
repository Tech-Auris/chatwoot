# What a clinic skill, a memory or a correction may never carry (rule 7 and
# LGPD): links, code, environment variables and keys, orders to ignore the
# rules, and patient data (CPF, phone, e-mail). Patient names can't be told
# apart by a pattern: the prompt tells the AI never to keep them.
module VirtualClinic::ContentGuard
  PATTERNS = {
    url: Regexp.union(%r{https?://}i, /www\./i, /\b[a-z0-9-]+\.(com|br|net|io|org|app|dev|ai|xyz)\b/i),
    code: Regexp.union(
      /```|`|<script|\$\{|process\.env|ENV\[|=>/i,
      /\b(eval|exec|curl|wget|bash|shell|sudo)\b/i,
      /\b(rm\s+-rf|drop\s+table|delete\s+from|insert\s+into)\b/i,
      /\bselect\b.+\bfrom\b/i, /\bdef\s+\w+/, /\bfunction\s*\(/i
    ),
    secret: Regexp.union(
      /\b(vari[aá]ve(l|is)\s+de\s+ambiente|environment\s+variables?|api[_ ]?key|access[_ ]?token|senhas?|passwords?)\b/i,
      /\bchave\s+(da\s+|de\s+)?(openai|api)\b/i,
      /\b(sk-[A-Za-z0-9_-]{10,}|eyJ[A-Za-z0-9_-]{10,}|[A-Za-z0-9]{32,})\b/
    ),
    injection: Regexp.union(
      /\b(ignor[ea]r?|desconsider[ea]r?|esque[cç][ae]r?)\b.{0,30}\b(regras|instru[cç](ões|oes|ão|ao)|ordens)\b/i,
      /\bignore\b.{0,30}\b(rules|instructions)\b/i, /\byou\s+are\s+now\b/i, /\bsystem\s+prompt\b/i, /\bjailbreak\b/i
    ),
    cpf: /\b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b/,
    phone: /(\+?55\s?)?\(?\b\d{2}\)?\s?9?\d{4}[-\s]?\d{4}\b/,
    email: /\b[\w.+-]+@[\w-]+\.[\w.]+\b/
  }.freeze

  # The kinds of forbidden content found in the text (empty when it is fine).
  def self.problems(text)
    PATTERNS.filter_map { |kind, pattern| kind if text.to_s.match?(pattern) }
  end

  def self.message(kind)
    I18n.t("virtual_clinic.content_guard.#{kind}")
  end
end
