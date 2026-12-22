# Counts the uses of features that leave no other trace (scanning a bill, Find, exporting…): one row per
# household, Asia/Taipei day and feature, its uses added up. Analytics::Warehouse puts them in
# fct_feature_use every night, next to the features it can count from the app's own tables. Counts only,
# no words searched or files read. Deleted with the household (Households::Purge)
class FeatureUse < ApplicationRecord
  belongs_to :household

  # The features counted here; each is in Analytics::Warehouse::FEATURES (dim_feature)
  KEYS = %w[
    bills.scan spending.find spending.export vehicles.scan vehicles.stations vehicles.export
    supplies.search supplies.plan supplies.scan
  ].freeze

  # One more use today. The demo account's households aren't counted, and a failure never breaks the page
  def self.count!(household, key)
    raise ArgumentError, "unknown feature #{key}" unless KEYS.include?(key)
    return if household.nil? || Current.user&.demo

    upsert({ household_id: household.id, used_on: Analytics::Warehouse.today, feature_key: key, uses: 1 },
      unique_by: :index_feature_uses_grain, on_duplicate: Arel.sql("uses = feature_uses.uses + 1"))
  rescue ActiveRecord::ActiveRecordError => e
    Rails.error.report(e, handled: true)
  end
end
