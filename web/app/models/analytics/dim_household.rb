# One household by its key (Analytics::Warehouse.key); no name, no id
class Analytics::DimHousehold < ApplicationRecord
  self.table_name = "dim_household"
end
