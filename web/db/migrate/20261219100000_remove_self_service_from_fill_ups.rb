# The Self-service switch is gone: the station's discount (自助加油 or not) is what tells them apart
class RemoveSelfServiceFromFillUps < ActiveRecord::Migration[8.1]
  def change
    remove_column :fill_ups, :self_service, :boolean, default: false, null: false
  end
end
