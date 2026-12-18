# A car's shape for its picture: hatchback or sedan (nil: a hatchback, the picture every car had before)
class AddBodyStyleToVehicles < ActiveRecord::Migration[8.1]
  def change
    add_column :vehicles, :body_style, :string
  end
end
