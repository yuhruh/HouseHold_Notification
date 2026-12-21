module Supplies
  # Edit item › Counted in: packs and boxes, or pieces. An item whose products come in different sizes
  # (a pack of 4 and a box of 40) adds up right only in pieces, since in packs the box counts the same
  # as a pack. Switching turns the item's whole history into the other unit, product by product with
  # its pack size (Supply#pack_sizes), so the counts, the usage rate and the price per unit stay true:
  # - every purchase: how many (× its size), and what was left before it;
  # - every count: the number, each brand's number, and how many a Used took;
  # - old prices: how many; and the starting guess and the alert level, by a typical size.
  # Back to packs, a pack that was opened still counts as one (rounded up), and a Used that took
  # pieces out of one becomes a count of what was left.
  # `packed_in` keeps the word for the packs ("pack", "box", "bag") while counted in pieces.
  class CountBy
    Line = Data.define(:key, :name, :packs, :size, :pieces)

    def self.call(supply, to:) = new(supply).call(to:)

    def initialize(supply)
      @supply = supply
      @brands = Brands.new(supply)
    end

    # Which way it can switch now: :pieces, :packs, or nil
    def direction
      return :packs if @supply.packed_in.present?
      :pieces if @supply.in_packs? && sizes.any? && (keys - sizes.keys).empty? && inner_units.one?
    end

    # Counted in boxes of one size, one product: what one box holds, [30, "piece"], so the Used ⌄ menu
    # can offer to count what's inside too (Supplies::UsedButtonsController) and Edit item can say what
    # that gives (the open box, Supplies::OpenBox). Nil when it can't switch, or sizes or products differ
    def one_box
      return unless direction == :pieces && sizes.values.uniq.one? && !@brands.several?
      # Every purchase and old price, not only each product's newest: a box of 30, then one of 60
      return unless (@supply.purchases.to_a + @supply.prices.to_a).filter_map(&:pack_size).uniq.one?

      [ sizes.values.first, inner_units.first ]
    end

    # Products with no pack size, when that's all that stops it (their names, "" for no brand)
    def missing_sizes = @supply.in_packs? ? keys - sizes.keys : []

    # Each product as it stands now, in packs and in pieces, for the question before switching
    def lines
      @brands.known_at.map do |key, left|
        size = sizes.fetch(key)
        packs, pieces = @supply.packed_in ? [ (left.to_f / size).ceil, left ] : [ left, left * size ]
        Line.new(key:, name: key.presence || @supply.name, packs:, size:, pieces:)
      end
    end

    def call(to:)
      raise ArgumentError, "can't count #{@supply.name} in #{to}" unless direction == to

      to_pieces = to == :pieces
      convert = ->(key, number) { to_pieces ? number * sizes.fetch(key) : (number.to_f / sizes.fetch(key)).ceil }
      in_units = ->(shares) { shares.sum { |key, left| convert.(key, left) } }
      before = ->(event) { @brands.known_at(event.at - 0.000001) }

      purchases = @supply.purchases.reject(&:new_record?).map do |purchase|
        key = Brands.key(purchase.product_name)
        size = purchase.pack_size || sizes.fetch(key)
        quantity = to_pieces ? purchase.quantity * size : [ (purchase.quantity.to_f / size).ceil, 1 ].max
        [ purchase, { quantity:, left_before: in_units.(before.(purchase)) } ]
      end
      counts = @supply.counts.reject(&:new_record?).map do |count|
        after = in_units.(@brands.known_at(count.at))
        changes = { level: after }
        changes[:by_product] = count.by_product.to_h { |key, left| [ key, convert.(key, left) ] } if count.by_product.present?
        if count.used_one
          used = in_units.(before.(count)) - after
          # Back in packs, a piece out of an opened pack used no whole pack: it stays as what was counted
          changes.merge!(used.positive? ? { used_count: used } : { used_one: false, used_count: 1, used_product: nil, used_purchase_id: nil, used_no_purchase: false })
        end
        [ count, changes ]
      end

      guess = scale(@supply.guess_days_per_unit, to_pieces, days: true)
      alert = scale(@supply.alert_when_left, to_pieces).to_i

      Supply.transaction do
        @supply.lock!
        purchases.each { |purchase, changes| purchase.update_columns(changes) }
        counts.each { |count, changes| count.update_columns(changes) }
        @supply.prices.select(&:pack_size).each do |price|
          price.update_columns(quantity: to_pieces ? price.quantity * price.pack_size : [ (price.quantity.to_f / price.pack_size).ceil, 1 ].max)
        end
        @supply.update_columns(unit: to_pieces ? inner_units.first : @supply.packed_in, packed_in: (@supply.unit if to_pieces),
                               guess_days_per_unit: guess, alert_when_left: alert)
        StockChanged.call(@supply)
      end
      @supply
    end

    private

    # Each product's pack size: { "Brand A" => 4, "" => 40 }
    def sizes = @sizes ||= @supply.pack_sizes.transform_values(&:first)

    # What the packs hold: pieces, rolls…, the same for every product
    def inner_units = @supply.pack_sizes.values.map(&:last).uniq

    def keys = (@brands.keys + @brands.known_at.keys).uniq

    # The starting guess (days one lasts) and the alert level follow the size bought most (in packs)
    def scale(number, to_pieces, days: false)
      return number if number.nil? || number.zero?
      packs = @supply.purchases.group_by { Brands.key(it.product_name) }.filter_map do |key, mine|
        [ key, mine.sum { to_pieces ? it.quantity : it.quantity / sizes[key] } ] if sizes.key?(key)
      end
      size = sizes.fetch(packs.max_by(&:last)&.first) { sizes.values.max }
      to_pieces == days ? [ (number.to_f / size).round, 1 ].max : number * size
    end
  end
end
