# A conversation is with an Auris persona (`persona`, as before) or with an
# agent the clinic created (`agent`); old conversations keep their persona.
class AddAgentToVirtualClinicThreads < ActiveRecord::Migration[7.1]
  def change
    change_column_null :virtual_clinic_threads, :persona, true
    add_reference :virtual_clinic_threads, :agent, foreign_key: { to_table: :virtual_clinic_agents, on_delete: :cascade }
  end
end
