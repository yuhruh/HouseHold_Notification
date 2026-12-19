module Vehicles
  module ScooterHelper
    # Carries out a FillUpImport's plan in one transaction, under the household's lock, planning again
    # inside it so a second click (or another member importing the same file) adds nothing twice.
    # Vehicles to add are made first (a "sold" one archived), starting odometers move to the first
    # imported reading, then every fill-up is saved through FillUp, so its own checks and maths run.
    # Keeps in `before` what Undo needs to put back.
    class Importer
      Result = Data.define(:imported, :replaced, :skipped, :new_vehicles)

      def self.call(...) = new(...).call

      def initialize(import, user:)
        @import = import
        @household = import.household
        @user = user
      end

      def call
        @household.with_lock do
          plan = Planner.new(@import)
          kind = @import.choices["discount_kind"].to_s.squish.first(40).presence
          before = { "start_odometers" => {}, "fill_ups" => {} }
          targets = vehicles_for(plan)
          plan.start_changes.each do |vehicle, from, to|
            before["start_odometers"][vehicle.id.to_s] = from
            vehicle.update_columns(start_odometer: to)
          end
          plan.replacing.each do |row|
            existing = row.existing
            before["fill_ups"][existing.id.to_s] = existing.attributes.slice(*FIELDS, "updated_at")
            # Stays the household's own fill-up (Undo puts its old values back rather than deleting it)
            existing.update!(attributes_for(row, targets, kind).except("vehicle", "filled_by", "created_by", "fill_up_import_id"))
          end
          plan.to_import.each { FillUp.create!(attributes_for(it, targets, kind)) }
          imported = plan.to_import.size
          @import.update!(imported_at: Time.current, before:, imported_count: imported,
                          skipped_count: plan.rows.size - imported - plan.replacing.size)
          Result.new(imported:, replaced: plan.replacing.size, skipped: @import.skipped_count, new_vehicles: targets.values.select { it.fill_up_import_id == @import.id })
        end
      end

      FIELDS = %w[filled_on odometer fuel litres unit_price discount_mode discount_value discount_kind paid paid_edited full_tank station].freeze

      private

      # { old vehicle key => the Vehicle its fill-ups go into }, adding the new ones
      def vehicles_for(plan)
        position = @household.vehicles.maximum(:position).to_i
        plan.vehicles.each_with_object({}) do |old, targets|
          next if old.target == "skip"
          targets[old.key] = plan.target_vehicle(old.target) || begin
            next unless plan.new_vehicles.include?(old)
            first, = old.odometers
            @household.vehicles.create!(kind: old.kind, brand: old.data["brand"], nickname: old.name, plate: old.data["plate"],
              year: old.data["year"], fuel: old.fuel, start_odometer: first, position: position += 1,
              archived_at: (Time.current if old.target == "sold"), fill_up_import: @import)
          end
        end
      end

      def attributes_for(row, targets, kind)
        {
          "household" => @household, "vehicle" => targets.fetch(row.old_vehicle.key), "filled_on" => row.date,
          "odometer" => row.odometer, "fuel" => row.fuel, "litres" => row.litres, "unit_price" => row.price,
          "discount_mode" => row.discount_mode, "discount_value" => row.discount_value,
          "discount_kind" => (kind if row.discount_value), "paid" => row.paid, "paid_edited" => row.paid_edited,
          "full_tank" => row.full_tank, "station" => row.station, "filled_by" => @user, "created_by" => @user,
          "fill_up_import_id" => @import.id, "price_source" => "imported"
        }
      end
    end
  end
end
