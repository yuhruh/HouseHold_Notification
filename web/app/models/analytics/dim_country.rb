# A country code and its English name, for the visit and sign-up facts
class Analytics::DimCountry < ApplicationRecord
  self.table_name = "dim_country"

  # The English name of a country code, or the code (for the map's countries no one is from yet)
  def self.name_of(code)
    @names = pluck(:country_code, :name).to_h if @names.blank?
    @names[code] || code
  end
end
