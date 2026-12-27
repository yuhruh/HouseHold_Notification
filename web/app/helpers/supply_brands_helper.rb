# Supplies by brand and batch: names, counts, expiry tags and which to use first
module SupplyBrandsHelper
  # One brand's count in its own word: "1 box" in an item counted in packs, else the item's unit
  def supply_brand_count(supply, brand)
    supply.in_packs? ? unit_count(supply.pack_word_for(brand.key), brand.left) : supply_count(supply, brand.left)
  end

  # Inventory's word after one brand's box: "boxes", or the item's unit ("packs", "pieces")
  def supply_brand_unit(supply, brand)
    unit_word(supply.in_packs? ? supply.pack_word_for(brand.key) : supply.unit, :other)
  end

  # The picks made in one "Which one did you use?" menu (counts, oldest first) that took from one of its
  # lines: a brand (`product`, its key) or one batch (`batch`, Supplies::Brands::Batch#id). That line
  # turns green and says how many (supplies/used_one_choice)
  def supply_picks_of(picked, product: nil, batch: nil)
    picked.select do |count|
      next count.used_product.to_s == product.to_s unless batch
      id = count.used_purchase_id ? count.used_purchase_id.to_s : (Supplies::Brands::NO_PURCHASE if count.used_no_purchase)
      id == batch
    end
  end

  # Picks whose line the menu no longer lists (that brand or batch has none left now), one group per
  # brand or batch: each keeps a green line of its own, without −1, so its "✓ Used" and Undo stay
  def supply_picks_finished(picked, brands)
    shown = brands.list.flat_map do |brand|
      brand.several_batches? ? brand.batches.flat_map { supply_picks_of(picked, batch: it.id) } : supply_picks_of(picked, product: brand.key)
    end
    (picked - shown).group_by { [ it.used_product.to_s, it.used_purchase_id ] }.values
  end

  # The ✓ line once that menu closes: "Used 2 Pantene · 5 → 3 bottles left" for one brand (batches of
  # it count as one), "Used 3 packs of 2 kinds · 5 → 2 packs left" for several: one total, as a plain
  # Used says it
  def supply_picks_line(supply, picked, forecast)
    left = supply_left(supply, forecast)
    count = picked.sum(&:used_count)
    was = supply_picks_was(supply, picked)
    with = was ? { was: number_with_delimiter(was) } : {}
    products = picked.map { it.used_product.to_s }.uniq
    return t("supplies.used_picks.#{was ? 'many_was' : 'many'}", count: supply_count(supply, count), kinds: products.size, left:, **with) if products.size > 1

    product = products.first.presence
    key = product ? "used_one_product" : "used_one"
    t("supplies.toast.#{key}#{'_was' if was}", count:, product:, left:, **with)
  end

  # The item's count before the picks in one "Which one did you use?" menu: what's left now plus what they
  # used (5 = 3 + 2). A count saved on another device meanwhile isn't in it, as for their Undo (undo_picks)
  def supply_picks_was(supply, picked)
    return if picked.blank?
    was = supply.level + picked.sum(&:used_count)
    was if was > supply.level
  end

  # "Used 1 here, Used 1 from Oct 21" (supplies/used_one_choice): `here` is said on the line tapped,
  # `from` on each other line the rest comes from, with __N__ for the number. A batch goes by its
  # expiry date (else the day it was bought), after its brand's name when the menu lists several brands
  def supply_spill_words(brand, supply, batch: nil, several: false)
    # `note_from` and `note_rest`: the item page's note says it without "Used" again (supply_split_note)
    unless batch
      who = supply_brand_name(brand, supply)
      return { here: t("supplies.brands.spill_here", count: "__N__"), from: t("supplies.brands.spill_from", count: "__N__", who:),
               note_from: t("supplies.brands.spill_note_from", count: "__N__", who:), note_rest: t("supplies.brands.spill_note_rest", who:) }
    end

    date = batch.expires_on || batch.purchase&.purchased_on
    kind = batch.expires_on ? "_expires" : (date ? "_bought" : "")
    who = date ? l(date, format: :short) : t("supplies.brands.no_purchase")
    who = "#{supply_brand_name(brand, supply)} #{who}" if several
    { here: t("supplies.brands.spill_here_batch", count: "__N__"), from: t("supplies.brands.spill_from#{kind}", count: "__N__", who:),
      note_from: t("supplies.brands.spill_note_from#{kind}", count: "__N__", who:), note_rest: t("supplies.brands.spill_note_rest#{kind}", who:) }
  end

  # The same words for any line of Supplies::Brands#lines (a batch is said with its brand when there are several)
  def supply_line_spill_words(brands, line, supply)
    return supply_spill_words(line, supply) unless line.is_a?(Supplies::Brands::Batch)
    supply_spill_words(brands.list.find { it.key == line.product }, supply, batch: line, several: brands.several?)
  end

  # The item page's "How many did you use?" for one line (supplies/brand_use): each number over what the
  # line shows (`left`) that the other lines can cover, as its Supplies::Brands#split parts
  def supply_use_splits(supply, forecast, line, left, amounts)
    return {} unless line && left.positive?
    brands = supply_brands(supply, forecast)
    amounts.select { it > left }.to_h { [ it, brands.split(line, left, it) ] }.compact
  end

  # The blue note under those buttons: "2 or 3: Used 1 here, 1 or 2 from Oct 21". With a pack-size
  # button (`packs`) the numbers would get long, so "the rest from Oct 21"; when the rest would come from
  # more than one line, "the rest from the others"
  def supply_split_note(supply, forecast, line, left, splits, packs:)
    return if splits.blank?
    here, rest = supply_split_words(supply, forecast, line, left, splits, packs:)
    t("supplies.brands.split_note", numbers: splits.keys.map(&:to_s).to_sentence(**supply_split_either), here:, rest:)
  end

  # One of those buttons, for screen readers: "Used 2: Expires May 08, 2031 (Used 1 here, 1 from Oct 21)"
  def supply_split_label(supply, forecast, line, left, amount, parts, who)
    here, rest = supply_split_words(supply, forecast, line, left, { amount => parts }, packs: {})
    t("supplies.brands.split_label", count: amount, product: who, here:, rest:)
  end

  def supply_split_either
    { words_connector: t("supplies.brands.spill_list"), two_words_connector: t("supplies.brands.spill_or"), last_word_connector: t("supplies.brands.spill_or") }
  end

  def supply_split_words(supply, forecast, line, left, splits, packs:)
    brands = supply_brands(supply, forecast)
    words = ->(each) { supply_line_spill_words(brands, each, supply) }
    others = splits.values.flat_map { |parts| parts.drop(1).map(&:first) }.uniq { brands.line_id(it) }
    rest = if others.one? && packs.empty?
      counts = splits.values.map { |parts| parts.drop(1).sum(&:last) }.uniq
      words.(others.first)[:note_from].sub("__N__", counts.map(&:to_s).to_sentence(**supply_split_either))
    elsif others.one? then words.(others.first)[:note_rest]
    else t("supplies.brands.spill_note_rest_others")
    end
    [ words.(line)[:here].sub("__N__", left.to_s), rest ]
  end

  # While that menu is open, the row or card it's on draws "~~5~~ → " too, hidden until its ✓ line shows
  # (used-line sets data-used-flash on the row or card then: green, and the arrow shows)
  def supply_picks_flash(supply, menu_state)
    was = supply_picks_was(supply, menu_state[:picked]) if menu_state
    { was: } if was
  end

  # What is left of each brand of an item (Supplies::Brands), worked out once per item on a page
  def supply_brands(supply, forecast) = (@supply_brands ||= {})[supply.id] ||= supply.brands(forecast)

  # A brand's name; a purchase with no brand named is the item itself, so it reads as the item's name
  def supply_brand_name(brand, supply) = brand.name || supply.name

  # On a To Buy or Favorites card (not an All row, which has only the category under the
  # name), under an item with several brands in stock: "2 Lux Shampoo 750ml · 1 Pantene Shampoo 700ml", the
  # brand bought last first. They add up to the number left shown beside it
  def supply_brand_split(supply, forecast)
    brands = supply_brands(supply, forecast)
    return unless brands.several?

    parts = brands.list.select { it.left.positive? }.reverse.map do |brand|
      safe_join([ tag.strong(number_with_delimiter(brand.left), class: "text-gray-900"), supply_brand_name(brand, supply), supply_brand_inside(supply, brand) ].compact, " ")
    end
    tag.p(safe_join(parts, " · "), class: "text-xs text-gray-600 [overflow-wrap:anywhere]") if parts.any?
  end

  # A brand in the −1 menu and on the item page: its name, and on the one to use first why it is
  # first (supply_first_tag)
  def supply_brand_title(brand, supply)
    first = supply_first_tag(brand.expires_on) if brand.first
    tag.span(safe_join([ supply_brand_name(brand, supply), first ].compact, " "), class: "block text-sm font-bold [overflow-wrap:anywhere]")
  end

  # The tag on the brand or batch to use first: "Expires first" (or "Expired") when its stock has an
  # expiry date, else "Oldest"
  def supply_first_tag(expires_on)
    word, tone = if expires_on.nil? then [ "oldest", "bg-sky-100 text-sky-900" ]
    elsif expires_on < Current.household.today then [ "expired", "bg-red-100 text-red-900" ]
    else [ "expires_first", "bg-amber-100 text-amber-900" ]
    end
    tag.span(t("supplies.brands.#{word}"), class: "ml-1 rounded-full px-1.5 py-px text-[11px] font-bold whitespace-nowrap #{tone}")
  end

  # "Expires Mar 12, 2027" / "Expired Mar 12, 2027" / "No expiry date"
  def supply_expiry(expires_on)
    return t("supplies.brands.no_expiry") unless expires_on
    t("supplies.brands.#{expires_on < Current.household.today ? "expired_on" : "expires_on"}", date: l(expires_on, format: :supply_date))
  end

  # "Expires Mar 12, 2027 · Bought Sep 28 · Coupang" (and the price per unit on the item page): the
  # purchase its stock to use first is from. The expiry date only when that purchase has one. Without
  # `dates` (the item page lists a brand's batches under it) only the store and price
  def supply_brand_source(brand, price: false, store: true, dates: true)
    purchase = brand.purchase
    return unless purchase
    safe_join([ (supply_expiry(purchase.expires_on) if dates && purchase.expires_on),
                (t("supplies.brands.bought", date: l(purchase.purchased_on, format: :short)) if dates), (purchase.store.presence if store),
                (supply_unit_prices(purchase) if price) ].compact_blank, " · ").presence
  end

  # The line under "Saved 2 bottles of Shampoo." after a restock while some was still left
  # (Supplies::UseFirst): which batch to use first and when each expires
  def supply_use_first_note(supply, purchase)
    note = Supplies::UseFirst.call(supply, purchase)
    return unless note

    date = ->(batch) { l(batch.expires_on, format: :supply_date) if batch.expires_on }
    amounts = { count: supply_count(supply, note.batch.left), date: date.(note.batch), older: supply_count(supply, note.older.left), older_date: date.(note.older) }
    key = note.kind == :new_first && note.older.expires_on.nil? ? :new_first_undated : note.kind
    t("supplies.purchases.create.use_first.#{key}", **amounts)
  end

  # One batch on the item page: "Expires Mar 12, 2027", tagged when it is the one to use first
  def supply_batch_title(batch)
    tag.span(safe_join([ supply_expiry(batch.expires_on), (supply_first_tag(batch.expires_on) if batch.first) ].compact, " "), class: "block text-sm font-bold")
  end

  # Under the stock with no purchase behind it: "No purchase logged · Add details ›" (the link for
  # people who can edit the item: Supplies::StockDetailsController)
  def supply_no_purchase_line(supply, link:)
    text = t("supplies.brands.no_purchase")
    return text unless link
    safe_join([ text, supply_add_details_link(supply) ], " · ")
  end

  # "Add details ›": the purchase the stock with none logged came from. On its own under a batch's
  # line when that line is a button (supplies/brand_use), since a link can't sit inside it
  def supply_add_details_link(supply)
    link_to(t("supplies.brands.add_details"), new_household_supply_stock_details_path(Current.household, supply), data: modal_link_data,
            class: "font-bold text-blue-700 underline")
  end

  # Under it: "Bought Sep 03 · Costco · NT$189/bottle" (store and price with `full`)
  def supply_batch_source(batch, full: true)
    purchase = batch.purchase
    return unless purchase
    safe_join([ t("supplies.brands.bought", date: l(purchase.purchased_on, format: :short)), (purchase.store.presence if full),
                (supply_unit_prices(purchase) if full) ].compact_blank, " · ")
  end

  # One brand's packs left in pieces, on the brand line: "(12 pieces)"; counted in pieces, the packs
  # or boxes they are: "(4 packs + 3 open)", "(1 box)". Nil when it has no size
  def supply_brand_inside(supply, brand)
    if supply.packed_in
      size, = supply.pack_sizes[brand.key]
      return size && t("supplies.brands.inside", count: supply_packs_of(supply, brand.left, size, supply.pack_word_for(brand.key)))
    end
    size, inner = supply.pack_sizes[brand.key] if supply.in_packs?
    t("supplies.brands.inside", count: unit_count(inner, brand.left * size)) if size
  end
end
