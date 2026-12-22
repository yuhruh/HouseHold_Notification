# One person by their key (Analytics::Warehouse.key); no name, email or id
class Analytics::DimUser < ApplicationRecord
  self.table_name = "dim_user"
end
