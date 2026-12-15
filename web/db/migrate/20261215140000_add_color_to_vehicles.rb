# The vehicle's paint (Vehicle::COLORS), chosen on Add and Edit. Its picture on Vehicles is drawn in
# that color (icons/vehicles/car_red.png); empty: today's black car or yellow scooter
class AddColorToVehicles < ActiveRecord::Migration[8.1]
  def change
    add_column :vehicles, :color, :string
    add_check_constraint :vehicles, "color IS NULL OR color IN ('white', 'black', 'silver', 'gray', 'red', 'blue', 'green', 'yellow', 'orange', 'brown')", name: "vehicles_color"
  end
end
