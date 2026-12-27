module Supplies
  # What is left of each brand of one item. The item still has one count, one usage rate and one
  # restock alert (Supply#level, Forecast); this only splits that count by the product named on each
  # purchase, so you can see and say which brand a bottle was.
  #
  # The item's purchases and counts are replayed in time order as lots, one per purchase:
  # - a purchase adds its quantity under its product ("" when none was named);
  # - −1 with a brand takes one from that brand (Used 3 takes three), a count made brand by brand sets each brand;
  # - any other change (a plain count, what was left before a purchase) takes from the lot to use
  #   first. Stock no purchase explains goes to the brand bought last, or to the first brand bought
  #   when there was none yet.
  # The lot to use first is the one that expires first; lots with no expiry date come after those
  # with one, in the order they were bought (the same day: the one entered first).
  # `known` is a brand's share of the last count. `left` is its share of the number shown now: the
  # usage the forecast estimates since that count is also taken from the lot to use first, so the
  # brands always add up to the total on screen.
  #
  # A brand restocked before the old stock ran out has several lots in stock, each with its own
  # expiry date: its `batches`, the one to use first on top. −1 on one batch names its purchase
  # (SupplyCount#used_purchase) and takes from that lot.
  #
  # Stock counted before any purchase was logged is a lot with no purchase: a batch with no expiry
  # date, used after the dated ones. Its −1 says so (SupplyCount#used_no_purchase), and "Add details"
  # (Supplies::AddStockDetails) can give it the purchase it came from, bought before `no_purchase_counted`.
  class Brands
    NO_BRAND = "".freeze
    # The batch with no purchase behind it, as −1 names it
    NO_PURCHASE = "none".freeze

    Lot = Struct.new(:key, :left, :purchase)
    # One purchase's stock still left now (or the stock with no purchase), of the brand `product`;
    # `first` marks the one to use first (of its brand, or of the item in #batches)
    Batch = Data.define(:purchase, :product, :left, :first) do
      def expires_on = purchase&.expires_on

      # What −1 sends: the purchase's id, or NO_PURCHASE
      def id = purchase ? purchase.id.to_s : NO_PURCHASE
    end
    # `purchase` is the one its stock to use first is from; `first` marks the brand to use first
    Brand = Data.define(:key, :name, :known, :left, :purchase, :first, :batches) do
      def named? = name.present?

      # When the stock of it to use first expires, if that purchase had a date
      def expires_on = purchase&.expires_on

      # Two or more purchases of it still in stock: the item page lists each with its own −1
      def several_batches? = batches.size > 1
    end

    # History, one group per lot (a purchase, or the stock no purchase explains): what each purchase,
    # −1 and count took from it or added to it, newest first. `unchanged`: counts that changed no lot
    History = Data.define(:groups, :unchanged)
    # One change to a lot: `amount` −2 for two used, +3 for three found; `left` what it had after
    Change = Data.define(:event, :amount, :left)
    Group = Data.define(:key, :purchase, :left, :changes) do
      def named? = key.present?
      def used = changes.sum { it.amount.negative? ? -it.amount : 0 }
      # Everything it ever held: what's left plus what was used (a count that went up adds to it)
      def total = left + used
      def finished? = left.zero?
      # When the last of it went (finished), or when it was first counted (stock with no purchase)
      def finished_at = changes.first&.event&.at
      def counted_at = changes.last&.event&.at
    end

    def self.key(product_name) = product_name.to_s

    # A purchase's product was corrected on Edit: the counts that named the old one follow it,
    # unless another purchase still has that name
    def self.renamed(supply, from:, to:)
      from, to = key(from), key(to)
      return if from == to || supply.purchases.any? { key(it.product_name) == from }

      supply.counts.each do |count|
        changes = {}
        changes[:used_product] = to if count.used_product == from
        if count.by_product&.key?(from)
          numbers = count.by_product.dup
          numbers[to] = numbers[to].to_i + numbers.delete(from).to_i
          changes[:by_product] = numbers
        end
        count.update_columns(changes) if changes.any?
      end
    end

    def initialize(supply, forecast = supply.forecast)
      @supply = supply
      @forecast = forecast
    end

    # The brands with some left at the last count, the one to use first on top
    def list
      @list ||= use_first(lots).select { it.left.positive? }.group_by(&:key).each_with_index.map do |(key, mine), index|
        Brand.new(key:, name: key.presence, known: mine.sum(&:left), left: mine.sum { now_left(it) }, purchase: mine.first.purchase,
                  first: index.zero?, batches: batches_of(mine))
      end
    end

    # Two or more brands in stock: −1 asks which one, and the lists show each brand's number
    def several? = list.size > 1

    # One brand, restocked before the old stock ran out: the item page lists its batches by expiry date
    def several_batches? = list.size == 1 && list.first.several_batches?

    def find(key) = list.find { it.key == key.to_s }

    # Every purchase with some left now, the one to use first on top (all brands)
    def batches = @batches ||= batches_of(use_first(lots))

    # A batch by its purchase's id (or NO_PURCHASE), while some of it is left
    def find_batch(id) = batches.find { it.id == id.to_s }

    # The lines "Which one did you use?" lists, in its order: each brand, or each batch of a brand
    # bought again before it ran out
    def lines = list.flat_map { it.several_batches? ? it.batches : [ it ] }

    # What a Used tap on one of those lines can take: what it had at the last count
    def known_of(line) = line.is_a?(Batch) ? known_left(line) : line.known

    # Used `amount` on a line that has fewer (`here`, what the menu showed it had): `here` from that line,
    # the rest from the other lines, top one first, each up to what it had at the last count.
    # [[line, how many], …], or nil when they don't have enough between them
    def split(line, here, amount)
      rest = amount - here
      parts = [ [ line, here ] ]
      lines.each do |other|
        break unless rest.positive?
        next if line_id(other) == line_id(line)
        take = [ known_of(other), rest ].min
        next unless take.positive?
        parts << [ other, take ]
        rest -= take
      end
      parts unless rest.positive? || here > known_of(line)
    end

    # A line of that menu, as its form names it (batch or product): Batch#first differs between a brand's
    # batches and #batches, so lines aren't compared whole
    def line_id(line) = line.is_a?(Batch) ? [ :batch, line.id ] : [ :product, line.key ]

    # How many of one batch the last count had (Batch#left is its share of the number shown now, which
    # takes the estimated usage since then off too): what a Used tap on it can take
    def known_left(batch) = lots.select { lot_id(it) == batch.id }.sum(&:left)

    # The stock with no purchase behind it, while some of it is left
    def no_purchase_batch = batches.find { it.purchase.nil? }

    # Where the stock with no purchase was first counted: the first count with some left before any
    # purchase was logged, or the first purchase (what was left before it). The purchase that stock
    # came from was bought before then
    def no_purchase_counted
      events.each do |event|
        return (event if event.left_before.positive?) if event.is_a?(SupplyPurchase)
        return event if event.level.positive?
      end
      nil
    end

    # How many of one purchase are left now (0 once it is used up)
    def left_of(purchase)
      lot = lots.find { it.purchase && it.purchase.id == purchase.id }
      lot ? now_left(lot) : 0
    end

    # Each brand's share of the last known count, or of the count as it stood at `time`:
    # product => how many (Supplies::Combine adds two items' shares together)
    def known_at(time = nil)
      at = time ? replay(events.select { it.at <= time }) : lots
      at.group_by(&:key).transform_values { |mine| mine.sum(&:left) }.select { |_, left| left.positive? }
    end

    # The item page's History: in stock first (the one to use first on top), then the ones used up,
    # the latest to run out first
    def history
      log = Hash.new { |all, lot| all[lot] = [] }.compare_by_identity
      lots = replay(events, log:)
      log.each_value { |changes| changes.reject! { |_, amount| amount.zero? } }
      groups = lots.select { it.purchase || log[it].any? }.map do |lot|
        left = lot.left
        changes = log[lot].reverse.map { |event, amount| Change.new(event:, amount:, left:).tap { left -= amount } }
        Group.new(key: lot.key, purchase: lot.purchase, left: lot.left, changes:)
      end
      in_stock, used_up = groups.partition { it.left.positive? }
      changed = log.values.flatten(1).map(&:first).to_set
      History.new(groups: use_first(in_stock) + used_up.sort_by { -(it.finished_at || Time.at(0)).to_f },
                  unchanged: events.reject { it.is_a?(SupplyPurchase) || changed.include?(it) }.reverse)
    end

    # A −1 tapped on the wrong brand or box (History › tap the line): the boxes that had enough left
    # just before it (a Used 3 needs 3), the one to use first on top, with the id −1 sends (Batch#id)
    # and how many each had; `current` marks the one it took from. Moving it keeps the item's count, so
    # every number after it stays right; only that box's share changes
    Choice = Data.define(:id, :key, :purchase, :left, :current)

    def choices_for(count)
      index = events.index { it.is_a?(SupplyCount) && it.id == count.id } or return []
      log = Hash.new { |all, lot| all[lot] = [] }.compare_by_identity
      replay(events.first(index + 1), log:)
      took = log.find { |_, changes| changes.any? { |event, amount| event.equal?(events[index]) && amount.negative? } }&.first
      use_first(replay(events.first(index))).filter_map do |lot|
        current = lot_id(lot) == lot_id(took)
        next unless lot.left.positive? && (lot.left >= count.used_count || current)

        Choice.new(id: lot_id(lot), key: lot.key, purchase: lot.purchase, left: lot.left, current:)
      end
    end

    # Nothing was bought or counted after it: removing it shifts no number after it
    def latest?(count) = events.last.is_a?(SupplyCount) && events.last.id == count.id

    # Every product this item was bought as: the names a brand-by-brand count may use
    # Bought first, first (the purchases come from the database in no set order)
    def keys = @supply.purchases.reject(&:new_record?).sort_by { [ it.purchased_on, it.id ] }.map { self.class.key(it.product_name) }.uniq

    private

    def lots = @lots ||= replay(events)

    # The id a Used tap sends for a lot (Batch#id): its purchase's id, or NO_PURCHASE
    def lot_id(lot) = lot&.purchase ? lot.purchase.id.to_s : (NO_PURCHASE if lot)

    # Each lot's share of the number shown now: the usage estimated since the last count comes off
    # the lots to use first
    def now_left(lot)
      @now_left ||= begin
        shown = lots.map(&:dup)
        take(shown, shown.sum(&:left) - @forecast.on_hand_rounded)
        {}.compare_by_identity.tap { |all| lots.each_with_index { |each, index| all[each] = shown[index].left } }
      end
      @now_left.fetch(lot, 0)
    end

    # The lots (already in the order to use them) with some left now, as batches
    def batches_of(lots)
      lots.filter_map { Batch.new(purchase: it.purchase, product: it.key, left: now_left(it), first: false) if now_left(it).positive? }
          .each_with_index.map { |batch, index| index.zero? ? batch.with(first: true) : batch }
    end

    # `log`: each lot => [[event, change], …] in time order, one entry per event that changed it
    def replay(events, log: nil)
      lots = []
      events.each do |event|
        note = log && lambda do |lot, amount|
          last = log[lot].last
          last && last[0].equal?(event) ? last[1] += amount : log[lot] << [ event, amount ]
        end
        if event.is_a?(SupplyPurchase)
          settle(lots, event.left_before, note)
          key = self.class.key(event.product_name)
          lots.each { it.key ||= key }
          add(lots, Lot.new(key, event.quantity, event))
        else
          if event.by_product.present?
            assign(lots, event.by_product, note)
          elsif (lot = event.used_purchase_id && lots.find { it.purchase&.id == event.used_purchase_id && it.left.positive? })
            take([ lot ], event.used_count, note)
          elsif (lot = event.used_no_purchase && lots.find { it.purchase.nil? && it.left.positive? })
            take([ lot ], event.used_count, note)
          elsif event.used_product
            take(lots.select { it.key == event.used_product }, event.used_count, note)
          end
          settle(lots, event.level, note)
        end
      end
      lots.each { it.key ||= NO_BRAND }
    end

    # By time; two at the same moment keep the order they were saved in (purchases, then counts), as
    # sort_by alone may swap them and a restock would then replay before the one it came after
    def events
      saved = ->(records) { records.reject(&:new_record?).sort_by(&:id) }
      @events ||= (saved.(@supply.purchases) + saved.(@supply.counts))
        .each_with_index.sort_by { |event, index| [ event.at, index ] }.map(&:first)
    end

    # Lots stay in the order they were bought, not logged: a restock logged today for something
    # bought in September is still the older stock
    def add(lots, lot)
      later = lots.index { it.purchase && it.purchase.purchased_on > lot.purchase.purchased_on }
      lots.insert(later || lots.size, lot)
    end

    # The order stock is used in: lots with an expiry date by that date, then the rest as bought
    def use_first(lots)
      lots.each_with_index.sort_by { |lot, index| [ lot.purchase&.expires_on ? 0 : 1, lot.purchase&.expires_on, index ] }.map(&:first)
    end

    # Bring the lots to a count of the whole item: too many go from the lot to use first, extra ones
    # join the brand bought last
    def settle(lots, target, note = nil)
      extra = lots.sum(&:left) - target
      return take(lots, extra, note) unless extra.negative?

      lot = lots.last || Lot.new(nil, 0, nil).tap { lots << it }
      lot.left -= extra
      note&.call(lot, -extra)
    end

    def take(lots, amount, note = nil)
      use_first(lots).each do |lot|
        break unless amount.positive?
        used = [ lot.left, amount ].min
        lot.left -= used
        amount -= used
        note&.call(lot, -used) if used.positive?
      end
    end

    # A count made brand by brand: each brand this item was bought as is set to its number (0 when
    # the count didn't list it); a name no purchase has is ignored
    def assign(lots, numbers, note = nil)
      lots.group_by(&:key).each do |key, mine|
        extra = mine.sum(&:left) - numbers[key].to_i
        if extra.negative?
          mine.last.left -= extra
          note&.call(mine.last, -extra)
        else
          take(mine, extra, note)
        end
      end
    end
  end
end
