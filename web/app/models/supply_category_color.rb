# One person's own colour for a supply category (Supplies › a category › Your colour): only they see
# it, in every list where the category shows. Without one they see the category's own colour
class SupplyCategoryColor < ApplicationRecord
  belongs_to :user
  belongs_to :supply_category

  validates :color, inclusion: { in: SupplyCategory::COLORS }
end
