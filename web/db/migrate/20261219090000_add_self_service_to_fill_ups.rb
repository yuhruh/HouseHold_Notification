# A fill-up at the self-service pumps: the station's discount is remembered apart for self-service and not
class AddSelfServiceToFillUps < ActiveRecord::Migration[8.1]
  def change
    add_column :fill_ups, :self_service, :boolean, default: false, null: false
  end
end
