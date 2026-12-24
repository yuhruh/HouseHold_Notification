# Daily, after the recurring bills are made: auto-pay bills with no company paid notice are marked paid
# on their due date (Autopay::Settle), each household on its own today
class AutopaySettleJob < ApplicationJob
  queue_as :default

  def perform
    Household.where(id: Category.where(autopay: true).select(:household_id)).find_each { Autopay::Settle.call(it) }
  end
end
