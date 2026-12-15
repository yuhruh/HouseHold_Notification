# Supplies by brand and batch: names, counts, expiry tags and which to use first
module SupplyBrandsHelper
  # One brand's count in its own word: "1 box" in an item counted in packs, else the item's unit
  def supply_brand_count(supply, brand)
    supply.in_packs? ? t("supplies.units.#{supply.pack_word_for(brand.key)}", count: brand.left) : supply_count(supply, brand.left)
  end

  # Inventory's word after one brand's box: "boxes", or the item's unit ("packs", "pieces")
  def supply_brand_unit(supply, brand)
    t("supplies.units.#{supply.in_packs? ? supply.pack_word_for(brand.key) : supply.unit}_other")
  end

  # A pick's ✓ line in "Which one did you use?": its brand ("" or none is the item itself) and, for one
  # batch with an expiry date, which ("Pantene · expires Apr 08, 2027")
  def supply_picked_name(supply, count)
    name = count.used_product.presence || supply.name
    expires = count.used_purchase&.expires_on
    expires ? "#{name} · #{supply_expiry(expires)}" : name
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
    safe_join([ text, link_to(t("supplies.brands.add_details"), new_household_supply_stock_details_path(Current.household, supply), data: modal_link_data,
                              class: "font-bold text-blue-700 underline") ], " · ")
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
    t("supplies.brands.inside", count: t("supplies.units.#{inner}", count: brand.left * size)) if size
  end
end
