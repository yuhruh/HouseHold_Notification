module Supplies
  # −1 ("used one", from the last known count, so taps never double-count the estimated usage in
  # between) or "I have N left" (a count you just made). With several brands in stock, −1 names the
  # brand the bottle was (and, on one batch's line, the purchase it was from), and a count gives each
  # brand's number (the count is their sum)
  class RecordCount
    # `amount`: how many were used (Used 3 from "Used 1 ▾"); the caller refuses more than is left.
    # `no_purchase`: from the stock with no purchase behind it (Supplies::Brands::NO_PURCHASE)
    # `at`: a past moment (Supplies::UsedDay) for a Used you forgot to tap; nil is now
    def self.used_one(supply, user:, amount: 1, product: nil, purchase: nil, no_purchase: false, at: nil)
      before = at ? level_at(supply, at) : supply.level
      call(supply, [ before - amount, 0 ].max, user:, at:, used_one: true, used_count: amount, used_product: product, used_purchase: purchase, used_no_purchase: no_purchase)
    end

    def self.by_brand(supply, numbers, user:)
      call(supply, numbers.values.sum, user:, by_product: numbers)
    end

    def self.call(supply, level, user:, at: nil, used_one: false, used_count: 1, used_product: nil, by_product: nil, used_purchase: nil, used_no_purchase: false)
      count = supply.counts.new(level:, counted_at: at, created_by: user, used_one:, used_count:, used_product:, by_product:, used_purchase:, used_no_purchase:)
      return count unless count.valid?

      SupplyCount.transaction do
        # Used taps after a past one each had one more than they have now
        shift_later(supply, at, -used_count) if at && used_one
        count.save!
        StockChanged.call(supply)
      end
      count
    end

    # A Used tap put on the wrong brand or box, moved to the one picked (a Brands::Choice), all of it
    # (a Used 3 moves 3). The count stays the same; only which box it took from changes
    def self.move(count, choice)
      supply = count.supply
      SupplyCount.transaction do
        count.update!(used_product: choice.key, used_purchase: choice.purchase, used_no_purchase: choice.purchase.nil?)
        StockChanged.call(supply)
      end
    end

    def self.undo(count)
      supply = count.supply
      SupplyCount.transaction do
        # Taking back a Used that isn't the newest (one saved on a past day): the Used taps after it get it back
        shift_later(supply, count.at, count.used_count, after_id: count.id) if count.used_one
        count.destroy!
        StockChanged.call(supply)
      end
    end

    # What was left at `at`: the last purchase or count up to then (Supplies::Timeline)
    def self.level_at(supply, at)
      Timeline.new(supply).events.select { it.at <= at }.last&.level_after || supply.level
    end

    # Moves each Used tap after `at` by `by`, up to the next count or restock (a number checked then
    # stays). `after_id`: at the same moment, only those saved after it
    def self.shift_later(supply, at, by, after_id: nil)
      stop = [ supply.purchases.reload.map(&:at).select { it > at }.min,
               supply.counts.where(used_one: false).where("counted_at > ?", at).minimum(:counted_at) ].compact.min
      later = supply.counts.where(used_one: true).where("counted_at > ?", at)
      later = later.or(supply.counts.where(used_one: true, counted_at: at).where("id > ?", after_id)) if after_id
      later = later.where("counted_at < ?", stop) if stop
      later.find_each { it.update_columns(level: [ it.level + by, 0 ].max) }
    end
  end
end
