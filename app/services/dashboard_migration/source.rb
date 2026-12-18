# Reads one clinic from the Dashboard DB (Supabase), as a hash of table name => rows (string keys),
# skipping the soft-deleted rows. Either straight from the database (DASHBOARD_DB_URL, a read-only
# user) or from a JSON file with the same shape, exported by running SQL in the Dashboard SQL Editor
# with the account id in place of $1.
class DashboardMigration::Source
  TABLES = %w[
    clinica ferramenta clinica_ferramenta unidade unidade_horario unidade_convenio unidade_plano categoria
    procedimento_categoria procedimento profissional profissional_agenda especialidade profissional_especialidade
    profissional_unidade_convenio ppcp
  ].freeze

  SQL = <<~SQL.squish.freeze
    with c as (select * from public.clinica where account_id = $1 and data_exclusao is null),
    un as (select * from public.unidade where clinica_id in (select id from c) and data_exclusao is null),
    uc as (select * from public.unidade_convenio where unidade_id in (select id from un) and data_exclusao is null),
    pr as (select * from public.profissional where unidade_id in (select id from un) and data_exclusao is null),
    pc as (select * from public.procedimento_categoria where unidade_id in (select id from un) and data_exclusao is null),
    pe as (select * from public.profissional_especialidade where profissional_id in (select id from pr) and data_exclusao is null),
    cf as (select * from public.clinica_ferramenta where clinica_id in (select id from c) and data_exclusao is null)
    select jsonb_build_object(
      'clinica', (select coalesce(jsonb_agg(to_jsonb(c)), '[]') from c),
      'clinica_ferramenta', (select coalesce(jsonb_agg(to_jsonb(cf)), '[]') from cf),
      'ferramenta', (select coalesce(jsonb_agg(to_jsonb(f)), '[]') from public.ferramenta f where f.id in (select ferramenta_id from cf)),
      'unidade', (select coalesce(jsonb_agg(to_jsonb(un)), '[]') from un),
      'unidade_horario', (select coalesce(jsonb_agg(to_jsonb(x) order by x.unidade_id, x.dia_semana, x.abre), '[]') from public.unidade_horario x
                          where x.unidade_id in (select id from un) and x.data_exclusao is null),
      'unidade_convenio', (select coalesce(jsonb_agg(to_jsonb(uc)), '[]') from uc),
      'unidade_plano', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.unidade_plano x
                        where x.unidade_convenio_id in (select id from uc) and x.data_exclusao is null),
      'categoria', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.categoria x),
      'procedimento_categoria', (select coalesce(jsonb_agg(to_jsonb(pc)), '[]') from pc),
      'procedimento', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.procedimento x
                       where x.unidade_id in (select id from un) and x.data_exclusao is null),
      'profissional', (select coalesce(jsonb_agg(to_jsonb(pr) order by pr.data_cadastro, pr.id), '[]') from pr),
      'profissional_agenda', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.profissional_agenda x
                              where x.profissional_id in (select id from pr) and x.data_exclusao is null),
      'profissional_especialidade', (select coalesce(jsonb_agg(to_jsonb(pe)), '[]') from pe),
      'especialidade', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.especialidade x where x.id in (select especialidade_id from pe)),
      'profissional_unidade_convenio', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.profissional_unidade_convenio x
                                        where x.profissional_id in (select id from pr) and x.data_exclusao is null),
      'ppcp', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.ppcp x where x.unidade_id in (select id from un) and x.data_exclusao is null)
    ) as data
  SQL

  def self.from_db(account_id, url: ENV.fetch('DASHBOARD_DB_URL'))
    connection = PG.connect(url)
    connection.exec('SET SESSION CHARACTERISTICS AS TRANSACTION READ ONLY')
    normalize(JSON.parse(connection.exec_params(SQL, [account_id]).getvalue(0, 0)))
  ensure
    connection&.close
  end

  def self.from_file(path)
    normalize(JSON.parse(File.read(path)))
  end

  def self.normalize(data)
    data = data.first['data'] if data.is_a?(Array) # an SQL Editor export: [{ "data": { ... } }]
    data = JSON.parse(data) if data.is_a?(String)
    TABLES.index_with { |table| Array(data[table]) }
  end
end
