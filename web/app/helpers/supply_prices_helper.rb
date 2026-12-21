# Supplies: packs and what is inside them, prices and unit prices, Paid lines and forms, and where to buy
module SupplyPricesHelper
  # Price per unit, worked out from the total: 1 decimal, none from 100 up
  def supply_unit_price(purchase) = supply_price(purchase.unit_price, purchase.currency)

  def supply_price(price, currency)
    precision = price >= 100 || price == price.round ? 0 : 1
    prefix = (Supplies::Currency[currency] || Supplies::Currency["TWD"]).symbol
    precision = 2 if currency == "USD" && price < 100
    "#{prefix}#{number_with_delimiter(number_with_precision(price, precision:))}"
  end

  # "NT$24.1/roll"; a purchase that says what was in its pack adds the price of one: "NT$60/pack ·
  # NT$15/piece" (each brand its own)
  # Nil for a purchase saved with no price ("Add details")
  def supply_unit_prices(purchase) = (supply_unit_price_parts(purchase).join(" · ") if purchase.priced?)

  def supply_unit_price_parts(purchase)
    unit = purchase.supply.in_packs? ? purchase.pack_word : purchase.supply.unit
    prices = [ t("supplies.unit_price", price: supply_unit_price(purchase), unit: unit_word(unit)) ]
    if purchase.packed?
      prices << t("supplies.unit_price", price: supply_price(purchase.piece_price, purchase.currency), unit: unit_word(purchase.pack_unit))
    end
    prices
  end

  # What's inside the packs left: "44 pieces", each brand's packs times its own size (Supply#pack_sizes).
  # Nil when a brand in stock has no size, or the brands hold different things (rolls and pieces)
  def supply_inside(supply, forecast)
    return supply_packs_left(supply, forecast) if supply.packed_in
    sizes = supply.pack_sizes
    return if sizes.empty? || !supply.in_packs?

    stocked = supply_brands(supply, forecast).list.select { it.left.positive? }
    return if stocked.empty? || stocked.any? { !sizes.key?(it.key) }

    sizes = stocked.map { sizes[it.key] }
    return unless sizes.map(&:last).uniq.one?

    unit_count(sizes.first.last, stocked.zip(sizes).sum { |brand, (size, _)| brand.left * size })
  end

  # Counted in pieces (Supplies::CountBy): the packs and boxes those pieces are, an opened one counted
  # as one ("≈ 17 packs + 1 box"), or nil when a product in stock has no size
  def supply_packs_left(supply, forecast)
    sizes = supply.pack_sizes
    stocked = supply_brands(supply, forecast).list.select { it.left.positive? }
    return if stocked.empty? || stocked.any? { !sizes.key?(it.key) }
    by_word = stocked.group_by { supply.pack_word_for(it.key) }.transform_values { |brands| brands.sum { (it.left.to_f / sizes[it.key].first).ceil } }
    t("supplies.counted_in.about", packs: supply_words(by_word, first: supply.packed_in))
  end

  # Counted in pieces: each size in stock (all of them when none is) with what it comes in, so Used
  # can take a whole one at once: { 4 => "pack", 40 => "box" }. With one product in stock, only its
  # own size
  def supply_pack_amounts(supply, forecast = nil)
    return {} unless supply.packed_in
    sizes = supply.pack_sizes
    stocked = forecast ? supply_brands(supply, forecast).list.select { it.left.positive? && sizes.key?(it.key) }.map(&:key) : []
    keys = stocked.presence || sizes.keys
    keys.map { [ sizes[it].first, supply.pack_word_for(it) ] }.uniq(&:first).sort_by(&:first).to_h
  end

  # One product's pieces as its packs: "5 packs", "4 packs + 3 open", in the word it comes in
  def supply_packs_of(supply, left, size, word = supply.packed_in)
    packs, rest = left.divmod(size)
    whole = unit_count(word, packs)
    return whole if rest.zero?
    packs.zero? ? t("supplies.counted_in.open_only", rest:) : t("supplies.counted_in.open", packs: whole, rest:)
  end

  # Stock whose purchase has no price yet (details saved with the stock you had, or "Add details"
  # without a price), with some still left: [purchase, left] for the newest, else nil. Where to buy
  # points it to Edit item, where the price goes, not to Restock (that would add more stock)
  def supply_unpriced_stock(supply)
    brands = supply.brands
    supply.purchases.reject { it.new_record? || it.priced? }.sort_by { [ -it.purchased_on.jd, -it.created_at.to_f ] }
          .lazy.map { [ it, brands.left_of(it) ] }.find { |_, left| left.positive? }
  end

  # Which units have the pack size row ("It comes in … of …"): packs, boxes and bags
  def supply_pack_labels = Supply::PACKS.to_h { [ it, t("supplies.form.pack_size", unit: unit_word(it)) ] }

  # Restock's "What did you buy?" chips: [short name, latest purchase] per product. The words every
  # product's name starts with ("INABA CIAO 啾嚕") are left off, so the chips show what differs;
  # the full name is what a tap fills in
  def supply_product_chips(supply)
    purchases = supply.past_products
    names = purchases.map { it.product_name.squish.split(" ") }
    shared = names.size > 1 ? names.map(&:size).min.times.take_while { |i| names.map { it[i] }.uniq.size == 1 }.size : 0
    purchases.zip(names).map do |purchase, words|
      short = words.drop(shared).join(" ").presence || words.join(" ")
      [ short.truncate(32), purchase ]
    end
  end

  # Restock's line: "18 now + 5 = 23 packs"
  def supply_restock_result(supply, now, added) = t("supplies.purchases.form.result", now:, added:, total: supply_count(supply, now + added))

  # What a "Bought before" chip fills in: the product, number, price (as paid, in its currency),
  # store and pack size of that product's last purchase
  def supply_product_chip_data(purchase)
    abroad = purchase.paid_abroad? && purchase.paid_currency != Current.household.default_currency
    packs = purchase.supply.packed_in && purchase.pack_size ? [ purchase.quantity / purchase.pack_size, 1 ].max : purchase.quantity
    { product: purchase.product_name.squish, quantity: packs, store: purchase.store.to_s,
      currency: abroad ? purchase.paid_currency : Current.household.default_currency,
      price: supply_amount_value(abroad ? purchase.paid_total || purchase.total_price : purchase.total_price).to_s }
  end

  # The pack-size controller's values on a form with supplies/_pack_size_field; `prefilled`: the size
  # in it came from the brand already typed in, so typing a new brand clears it
  def supply_pack_data(supply, prefilled: false)
    { pack_size_labels_value: supply_pack_labels.to_json, pack_size_sizes_value: supply.pack_sizes.to_json,
      pack_size_names_value: supply.pack_names.to_json, pack_size_word_value: supply.pack_word.to_s,
      pack_size_item_name_value: supply.name.to_s, pack_size_prefilled_value: prefilled.present? }
  end

  # "NT$289 for 12 · NT$24.1/roll". A narrow card breaks the line only between its parts, never inside
  # one ("NT$360 ⏎ for 6", "每捲 ⏎ NT$24.1")
  def supply_price_line(purchase)
    return unless purchase.priced?
    total = t("supplies.price_line", total: money(purchase.total_price, purchase.currency), quantity: purchase.quantity)
    supply_parts([ total, *supply_unit_price_parts(purchase) ])
  end

  # What a purchase cost: "NT$250", and for one made abroad the price there in brackets,
  # "NT$250 (JP¥1,196)"
  def supply_cost(entry)
    return unless entry.priced?
    home = money(entry.total_price, entry.currency)
    return home unless entry.paid_abroad?
    safe_join([ home, tag.span("(#{money(entry.paid_total, entry.paid_currency)})", class: "text-gray-600") ], " ")
  end

  # Price history, under a price paid abroad: "Paid JP¥1,196 by card, with fee" (the card's fee is in
  # the amount), "… by card, without fee", "… in cash"
  def supply_paid_line(entry)
    return unless entry.paid_abroad?
    how = if entry.paid_by == "cash" then "cash"
    elsif entry.paid_by != "card" then "plain"
    elsif entry.card_fee_included.nil? then "card"
    else entry.card_fee_included ? "card_with_fee" : "card_without_fee"
    end
    t("supplies.paid.line.#{how}", amount: money(entry.paid_total, entry.paid_currency))
  end

  # What the price field opens on (supplies/_price_field): the currency and the price as typed, how
  # it was paid, and the two home-currency boxes. A price paid abroad opens as it was saved (or as it
  # was typed, when the form was refused); anything else on what this household chose last time
  def supply_paid_form(record)
    home = Supplies::Currency[Current.household.default_currency]
    abroad = record.paid_abroad? && record.paid_currency != home.code
    last = Supplies::PaidAmount.defaults(Current.household)
    card = abroad && record.paid_by ? record.paid_by == "card" : last[:paid_by] == "card"
    included = abroad && !record.card_fee_included.nil? ? record.card_fee_included : last[:card_fee_included]
    # Saved, total_price is the home amount and paid_total the price; as typed, total_price is the price
    saved = record.total_price if abroad && record.paid_total
    { home:, entry: (Supplies::Currency[record.paid_currency] if abroad) || home, card:, included:,
      price: abroad ? record.paid_total || record.total_price : record.total_price,
      fee: (record.card_fee_percent if abroad) || last[:card_fee_percent],
      home_total: record.home_total.presence || (saved unless card && included),
      home_total_with_fee: record.home_total_with_fee.presence || (saved if card && included) }
  end

  # On a form with a price field: what paid_currency_controller works with. The currencies, where
  # to ask for a rate, and the lines it writes under the amounts, with the numbers left for it to
  # fill in. unit: the item's unit ("piece"), for "NT$125 a piece"; without one (a new item, whose
  # unit can still change) the lines leave the price per unit out
  def supply_paid_data(unit: nil)
    home = Supplies::Currency[Current.household.default_currency]
    blank = { price: "%{price}", typed: "%{typed}", app: "%{app}" }
    texts = %w[card cash typed].flat_map do |mode|
      [ [ "#{mode}Plain", t("supplies.paid.hint.#{mode}_plain", **blank) ], ([ mode, t("supplies.paid.hint.#{mode}", unit:, **blank) ] if unit) ].compact
    end.to_h
    texts.merge!(rate: t("supplies.paid.rate_line", one: "%{one}", rate: "%{rate}", date: "%{date}"), useApp: t("supplies.paid.use_app", app: "%{app}"),
                 noRate: t("supplies.paid.no_rate", currency: "%{currency}", symbol: home.symbol), withFee: t("supplies.paid.with_fee", percent: "%{percent}"),
                 amount: t("supplies.paid.amount", symbol: home.symbol), amountToSave: t("supplies.paid.amount_to_save", symbol: home.symbol))
    { controller: "paid-currency", paid_currency_home_value: home.code, paid_currency_locale_value: I18n.locale,
      paid_currency_url_value: exchange_rate_household_supplies_path(Current.household), paid_currency_texts_value: texts.to_json,
      paid_currency_currencies_value: Supplies::Currency::ALL.transform_values { { symbol: it.symbol, decimals: it.decimals } }.to_json }
  end

  # A number box's value without a pointless ".0": 1196, 18.99
  def supply_amount_value(amount)
    return if amount.blank?
    amount = amount.to_d
    amount == amount.round ? amount.to_i : amount
  end

  # Where to buy folded: one brand "Cheapest at Costco: NT$289/bottle"; several, the price range from
  # the cheapest brand to the dearest (each at its cheapest) and how many there are:
  # "NT$7.0 – 8.6/piece · 4 brands · 2 stores"
  def supply_buy_summary(supply, where)
    # Bought, with no price yet: "No prices yet", not "No purchases yet" above "4 boxes · price not added yet"
    return t(supply.purchases.any?(&:persisted?) ? "supplies.show.no_prices" : "supplies.show.no_purchases") unless where.any?
    return t("supplies.show.cheapest_at", store: where.stores.first.name, prices: supply_unit_prices(where.stores.first.best)) unless where.several_brands?

    counts = [ t("supplies.show.brand_count", count: where.brands.size), (t("supplies.show.store_count", count: where.stores.size) if where.several_stores?) ]
    t("supplies.show.buy_summary", range: supply_buy_range(where), counts: counts.compact.join(" · "))
  end

  # The cheapest brand's price to the dearest's, at the price they're compared at: "NT$7.0 – 8.6/piece",
  # or one price when they round the same
  def supply_buy_range(where)
    low, high = where.brands.first.best, where.brands.last.best
    currency = low.currency
    low_text, high_text = supply_price(where.price_of(low), currency), supply_price(where.price_of(high), currency)
    price = low_text == high_text ? low_text : "#{low_text} – #{high_text.sub(/\A[^\d]+/, "")}"
    unit = where.per_piece? ? low.pack_unit : low.supply.unit
    t("supplies.unit_price", price:, unit: unit_word(unit))
  end

  # A brand's name on Where to buy: the product, or the item's own name when none was given
  def supply_offer_name(supply, key) = key.presence || supply.name

  # The price a brand is compared at (per piece, or per unit), and the other one if there is one:
  # ["NT$7.0/piece", "NT$27.8/pack"]
  def supply_offer_prices(entry, where)
    unit, piece = supply_unit_price_parts(entry)
    where.per_piece? ? [ piece, unit ] : [ unit, piece ]
  end

  # How much more than the cheapest of all: "+NT$0.5 a piece"
  def supply_more_than_cheapest(entry, where, more)
    unit = where.per_piece? ? entry.pack_unit : entry.supply.unit
    t("supplies.show.more_a", price: supply_price(more, entry.currency), unit: unit_word(unit))
  end

  # Where and when a brand was bought, and for how much: "PX Mart · Dec 3 · NT$115 for 4"
  def supply_offer_bought(entry, store: nil)
    total = t("supplies.price_line", total: money(entry.total_price, entry.currency), quantity: entry.quantity)
    [ (t("supplies.show.old_price") if entry.old_price?), store, l(entry.purchased_on, format: :short), total ].compact.join(" · ")
  end

  # The same brand at another store, on its "also:" line: "PX Mart NT$7.4/piece (Dec 3)", "Costco NT$7.2/piece (2×)"
  def supply_offer_elsewhere(offer, where)
    seen = offer.times > 1 ? t("supplies.show.times", count: offer.times) : l(offer.best.purchased_on, format: :short)
    t("supplies.show.offer_elsewhere", store: offer.store, price: supply_offer_prices(offer.best, where).first, seen:)
  end

  # A store's box on Where to buy, By store: "4 brands · last Nov 21 · NT$659"
  def supply_store_facts(store)
    brands = store.offers.map(&:brand).uniq.size
    spent = money(store.spent, store.offers.first.best.currency) if store.spent.positive?
    [ t("supplies.show.brand_count", count: brands), t("supplies.show.store_last", date: l(store.last_on, format: :short)), spent ].compact.join(" · ")
  end

  # Total spent on an item, since its first purchase, and about how much a month
  def supply_spending(supply)
    purchases = supply.purchases.select(&:priced?)
    return nil if purchases.empty?
    first = purchases.map(&:purchased_on).min
    total = purchases.sum(&:total_price)
    months = [ (supply.household.today - first).to_f / 30.4, 1 ].max
    currency = purchases.first.currency
    t("supplies.show.total_spent", total: money(total, currency), since: l(first, format: :supply_month), monthly: money((total / months).round, currency))
  end
end
