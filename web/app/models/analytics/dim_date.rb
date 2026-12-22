# One calendar day (Asia/Taipei). See db/migrate/*_create_analytics_star_schema.rb
class Analytics::DimDate < ApplicationRecord
  self.table_name = "dim_date"
end
