# Where visitors come from (a utm_source or a site), and what kind of place it is. See db/migrate/*_create_visit_and_feature_tracking.rb
class Analytics::DimSource < ApplicationRecord
  self.table_name = "dim_source"
end
