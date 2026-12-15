module SuppliesHelper
  STATUS_ORDER = %i[out buy_now buy_soon expiring ok not_enough_data].freeze
  # Each group has its own colour, soft in dark mode and told apart by lightness as well as hue: red
  # out or buy now, amber buy within 7 days, violet expiring, grey not enough data yet. Fixed hex values
  # with dark: variants, so dark.css's mirrored palette (which turns red-100 and amber-100 into two
  # loud, look-alike browns) doesn't touch them
  TONE = {
    now: { card: "bg-[#fee2e2] dark:bg-[#4b1d1b]", ink: "text-[#991b1b] dark:text-[#ffb4b0]", line: "border-[#991b1b] dark:border-[#ffb4b0]" },
    soon: { card: "bg-[#fef3c7] dark:bg-[#443617]", ink: "text-[#92400e] dark:text-[#f2d995]", line: "border-[#92400e] dark:border-[#f2d995]" },
    expiring: { card: "bg-[#ede9fe] dark:bg-[#302749]", ink: "text-[#5b21b6] dark:text-[#d1c5fa]", line: "border-[#5b21b6] dark:border-[#d1c5fa]" },
    no_data: { card: "bg-[#f3f4f6] dark:bg-[#27292d]", ink: "text-[#374151] dark:text-[#cdd1d8]", line: "border-[#374151] dark:border-[#cdd1d8]" },
    ok: { card: "bg-white dark:bg-[#282228]", ink: "text-[#166534] dark:text-[#9fdcb0]", line: "border-[#166534] dark:border-[#9fdcb0]" }
  }.freeze
  TONE_OF = { out: :now, buy_now: :now, buy_soon: :soon, expiring: :expiring, not_enough_data: :no_data, ok: :ok }.freeze
  BAR = { out: "bg-red-600", buy_now: "bg-red-600", buy_soon: "bg-amber-500", expiring: "bg-violet-500", ok: "bg-green-600", not_enough_data: "bg-gray-400" }.freeze

  # Nothing left as far as the app knows (the count, or the estimate shown, is 0): −1 is off and a
  # pop-up says to restock. A purchase or "I have N left" turns −1 back on
  def supply_used_up?(forecast) = forecast.on_hand_rounded.zero?

  def supply_tone(status, part) = TONE.fetch(TONE_OF.fetch(status)).fetch(part)

  # "3 rolls", "1 bottle" ("~2 rolls" when it's an estimate between counts)
  def supply_count(supply, count, estimate: false)
    text = t("supplies.units.#{supply.unit}", count:)
    estimate && count.positive? ? "~#{text}" : text
  end

  # Counted in packs with a product that comes in a box, each word added up: "17 packs + 1 box"
  def supply_left(supply, forecast)
    left = forecast.on_hand_rounded
    # Only an item counted in packs with a product in another word adds up word by word
    unless forecast.estimated? || !supply.in_packs? || supply.pack_names.empty?
      brands = supply_brands(supply, forecast).list
      words = supply_words_left(supply, brands.to_h { [ it.key, it.left ] }) if brands.sum(&:left) == left
    end
    words || supply_count(supply, left, estimate: forecast.estimated?)
  end

  # Counted in packs, what each brand has left in the word it comes in, added up word by word, the
  # item's own word first: "17 packs + 1 box". Nil when they are all in the item's word
  def supply_words_left(supply, shares)
    return unless supply.in_packs?
    by_word = shares.select { |_, left| left.positive? }.group_by { |key, _| supply.pack_word_for(key) }.transform_values { it.sum(&:last) }
    supply_words(by_word, first: supply.unit) unless by_word.empty? || by_word.keys == [ supply.unit ]
  end

  # { "pack" => 17, "box" => 1 } as "17 packs + 1 box", `first`'s word first
  def supply_words(by_word, first:)
    by_word.sort_by { |word, _| [ word == first ? 0 : 1, Supply::PACKS.index(word) || 9 ] }
           .map { |word, count| t("supplies.units.#{word}", count:) }.join(" + ")
  end

  # One brand's count in its own word: "1 box" in an item counted in packs, else the item's unit
  def supply_brand_count(supply, brand)
    supply.in_packs? ? t("supplies.units.#{supply.pack_word_for(brand.key)}", count: brand.left) : supply_count(supply, brand.left)
  end

  # Inventory's word after one brand's box: "boxes", or the item's unit ("packs", "pieces")
  def supply_brand_unit(supply, brand)
    t("supplies.units.#{supply.in_packs? ? supply.pack_word_for(brand.key) : supply.unit}_other")
  end

  # What the take-one-off button says, in the item's own unit: "Used 1 bottle", "Used 1 roll"
  def supply_used_one(supply) = t("supplies.actions.used_one", amount: supply_count(supply, 1))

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

  # Each person's star colour (Supplies::Starrers::COLORS): the fill and text of their button and tag,
  # the star itself and the tag's outline
  STAR_TONE = {
    "amber" => { fill: "bg-amber-100", ink: "text-amber-900", icon: "text-amber-700", line: "border-amber-700" },
    "teal" => { fill: "bg-teal-100", ink: "text-teal-900", icon: "text-teal-700", line: "border-teal-700" },
    "violet" => { fill: "bg-violet-100", ink: "text-violet-900", icon: "text-violet-700", line: "border-violet-700" },
    "rose" => { fill: "bg-rose-100", ink: "text-rose-900", icon: "text-rose-700", line: "border-rose-700" },
    "sky" => { fill: "bg-sky-100", ink: "text-sky-900", icon: "text-sky-700", line: "border-sky-700" },
    "lime" => { fill: "bg-lime-100", ink: "text-lime-900", icon: "text-lime-700", line: "border-lime-700" }
  }.freeze
  # Supply category colours (SupplyCategory::COLORS, ten; nil is grey) in the palette the person picked:
  # Earthy (muted, the default) or Clear (brighter). Red, amber and violet are left out, as they mean Buy now,
  # Buy soon and Expiring. fill/line/ink: a chip or pill; solid/edge: a chosen chip (white text) and a
  # dot. Arbitrary colours aren't mirrored in dark mode: the light fills stay, dimmed like a press button
  CATEGORY_TONE = {
    "earthy" => {
      "blue" => { fill: "bg-[#e6eef5]", line: "border-[#5b7f9e]", ink: "text-[#24384a]", solid: "bg-[#46657f]", edge: "border-[#46657f]" },
      "navy" => { fill: "bg-[#e3e7f4]", line: "border-[#50639c]", ink: "text-[#1d2850]", solid: "bg-[#3d4f85]", edge: "border-[#3d4f85]" },
      "berry" => { fill: "bg-[#f3e3ee]", line: "border-[#a05486]", ink: "text-[#4f1a3d]", solid: "bg-[#84406f]", edge: "border-[#84406f]" },
      "brown" => { fill: "bg-[#eee7e1]", line: "border-[#8a6e5a]", ink: "text-[#3d2c20]", solid: "bg-[#6e5646]", edge: "border-[#6e5646]" },
      "moss" => { fill: "bg-[#e9f0dc]", line: "border-[#6f8a3a]", ink: "text-[#2f3d12]", solid: "bg-[#5a7230]", edge: "border-[#5a7230]" },
      "teal" => { fill: "bg-[#e3efe8]", line: "border-[#4f8a6b]", ink: "text-[#1f3d2e]", solid: "bg-[#3d6f55]", edge: "border-[#3d6f55]" },
      "orange" => { fill: "bg-[#f6e7dc]", line: "border-[#b26b3f]", ink: "text-[#5a2e14]", solid: "bg-[#95552d]", edge: "border-[#95552d]" },
      "green" => { fill: "bg-[#f3efd9]", line: "border-[#9a8a35]", ink: "text-[#45400f]", solid: "bg-[#7a6c22]", edge: "border-[#7a6c22]" },
      "purple" => { fill: "bg-[#ece6f1]", line: "border-[#7d6796]", ink: "text-[#3a2c4a]", solid: "bg-[#64507c]", edge: "border-[#64507c]" },
      "pink" => { fill: "bg-[#f5e4e6]", line: "border-[#b35a68]", ink: "text-[#5c1f2a]", solid: "bg-[#8f4250]", edge: "border-[#8f4250]" }
    },
    "clear" => {
      "blue" => { fill: "bg-[#e0f2fe]", line: "border-[#0284c7]", ink: "text-[#0c4a6e]", solid: "bg-[#0369a1]", edge: "border-[#0369a1]" },
      "navy" => { fill: "bg-[#dbeafe]", line: "border-[#2563eb]", ink: "text-[#1e3a8a]", solid: "bg-[#1d4ed8]", edge: "border-[#1d4ed8]" },
      "berry" => { fill: "bg-[#fae8ff]", line: "border-[#c026d3]", ink: "text-[#701a75]", solid: "bg-[#a21caf]", edge: "border-[#a21caf]" },
      "brown" => { fill: "bg-[#efe8e2]", line: "border-[#8c7260]", ink: "text-[#3f3127]", solid: "bg-[#6f5848]", edge: "border-[#6f5848]" },
      "moss" => { fill: "bg-[#dcfce7]", line: "border-[#16a34a]", ink: "text-[#14532d]", solid: "bg-[#15803d]", edge: "border-[#15803d]" },
      "teal" => { fill: "bg-[#ccfbf1]", line: "border-[#0d9488]", ink: "text-[#134e4a]", solid: "bg-[#0f766e]", edge: "border-[#0f766e]" },
      "orange" => { fill: "bg-[#ffedd5]", line: "border-[#ea580c]", ink: "text-[#7c2d12]", solid: "bg-[#c2410c]", edge: "border-[#c2410c]" },
      "green" => { fill: "bg-[#ecfccb]", line: "border-[#65a30d]", ink: "text-[#365314]", solid: "bg-[#4d7c0f]", edge: "border-[#4d7c0f]" },
      "purple" => { fill: "bg-[#e0e7ff]", line: "border-[#4f46e5]", ink: "text-[#312e81]", solid: "bg-[#4338ca]", edge: "border-[#4338ca]" },
      "pink" => { fill: "bg-[#fce7f3]", line: "border-[#db2777]", ink: "text-[#831843]", solid: "bg-[#be185d]", edge: "border-[#be185d]" }
    }
  }.freeze
  CATEGORY_GREY = { fill: "bg-[#f3f4f6]", line: "border-[#6b7280]", ink: "text-[#1f2937]", solid: "bg-[#4b5563]", edge: "border-[#4b5563]" }.freeze

  def supply_palette = Current.user&.supply_palette.presence_in(CATEGORY_TONE.keys) || "earthy"

  # A colour (nil: grey) in this person's palette, or another one (the palette switch shows both)
  def supply_color_tone(color, palette: supply_palette) = CATEGORY_TONE.fetch(palette)[color] || CATEGORY_GREY

  # The person's own colours (Your colour), by category id
  def my_supply_colors
    @my_supply_colors ||= Current.user ? Current.user.supply_category_colors.pluck(:supply_category_id, :color).to_h : {}
  end

  # The colour this person sees a category in: their own, else the category's
  def supply_color_for(category) = my_supply_colors[category.id] || category.color

  def supply_category_tone(category) = supply_color_tone(supply_color_for(category))

  # The category under an item's name (All rows, To Buy and Favorites cards): a pill in its colour
  def supply_category_pill(category)
    look = supply_category_tone(category)
    tag.span(category.name, class: "inline-flex items-center whitespace-nowrap rounded-full border-[1.5px] px-2 text-xs leading-[18px] font-bold align-middle #{look[:fill]} #{look[:line]} #{look[:ink]} dark:brightness-[0.85]")
  end

  # A round swatch: a category's colour in the Settings list, a palette's on its switch
  def supply_color_dot(color, palette: supply_palette, size: "h-3.5 w-3.5")
    tag.span(class: "inline-block flex-none rounded-full #{size} #{supply_color_tone(color, palette:)[:solid]} dark:brightness-[0.85]", "aria-hidden": "true")
  end

  # The All tab's category chips in colour groups (the colours this person sees): each colour where its
  # first category is (Settings order), its categories together, grey ones last.
  # [category, first of a later group?] pairs
  def supply_category_groups(categories)
    color = categories.to_h { [ it, supply_color_for(it) ] }
    colors = color.values.uniq.partition(&:itself).flatten(1)
    ordered = categories.sort_by.with_index { |category, i| [ colors.index(color[category]), i ] }
    ordered.each_with_index.map { |category, i| [ category, i.positive? && color[ordered[i - 1]] != color[category] ] }
  end

  STAR_PATH ="M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.9l-5.2 2.7 1-5.8L3.5 9.7l5.9-.9z".freeze

  # Who can star in this household, with their colours; one lookup for the whole page
  def supply_starrers = @supply_starrers ||= Supplies::Starrers.new(Current.household)

  # Owners and co-owners star an item in use; a viewer, or anyone on an archived item, only sees the stars
  def supply_can_star?(supply) = supply.archived_at.nil? && policy(supply).update? && supply_starrers.person(Current.user).present?

  def supply_star_icon(size, filled: true, tone: nil)
    tag.svg(tag.path(d: STAR_PATH), class: "#{size} shrink-0 #{tone}", viewBox: "0 0 24 24", fill: (filled ? "currentColor" : "none"),
            stroke: "currentColor", "stroke-width": "2", "stroke-linejoin": "round", "aria-hidden": "true")
  end

  # Someone's star on an item: a small tag in their colour with their initial, or their name (the item page)
  def supply_star_tag(person, name: false)
    tone = STAR_TONE.fetch(person.color)
    said = t("supplies.favorite.by", name: person.name)
    text = name ? [ tag.span(person.name) ] : [ tag.span(person.initial, aria: { hidden: true }), tag.span(said, class: "sr-only") ]
    tag.span(safe_join([ supply_star_icon("h-3 w-3", tone: tone[:icon]), *text ]), title: (said unless name),
             class: "inline-flex h-6 shrink-0 items-center gap-0.5 rounded-full border-[1.5px] pl-1.5 pr-2 text-xs leading-none font-extrabold #{tone[:fill]} #{tone[:ink]} #{tone[:line]}")
  end

  # The other people's stars on an item, beside your own star button; all of them where there is no
  # button (a viewer, an archived item)
  def supply_star_tags(supply, name: false)
    people = supply_starrers.of(supply)
    people = people.reject { it.user == Current.user } if supply_can_star?(supply)
    safe_join(people.map { supply_star_tag(it, name:) }, " ")
  end

  # The item page, under the name: "Also starred by ★ Sam" ("Starred by" when your own star isn't on it)
  def supply_starred_by(supply)
    tags = supply_star_tags(supply, name: true)
    return if tags.blank?

    mine = supply_can_star?(supply) && supply_starrers.starred_by?(supply, Current.user)
    tag.p(safe_join([ tag.span(t(mine ? "supplies.favorite.also_by" : "supplies.favorite.starred_by")), tags ], " "),
          class: "flex flex-wrap items-center gap-1.5 text-sm text-gray-700")
  end

  # A "Starred by" chip on Favorites, one at a time: Everyone, or a person with a star in their colour
  # (the row is also the key to the colours). The count is its own element, so a star updates it in place
  def supply_star_chip(label, path, count:, count_id:, chosen:, person: nil)
    tone = STAR_TONE.fetch(person.color) if person
    look = if !chosen then "border-(--card-line) bg-white font-semibold"
    elsif tone then "#{tone[:line]} #{tone[:fill]} #{tone[:ink]} font-extrabold"
    else "border-blue-700 bg-blue-100 font-bold text-blue-900"
    end
    link_to path, class: "inline-flex min-h-9 items-center gap-1.5 rounded-full border-2 px-3 text-sm #{look}", "aria-current": (chosen ? "true" : nil) do
      safe_join([ (supply_star_icon("h-4 w-4", tone: tone[:icon]) if tone), tag.span(label), tag.span(count, id: count_id, class: "text-xs font-extrabold") ].compact, " ")
    end
  end

  # The Favorites tab's count: its own element (hidden at 0), so starring an item updates it in place
  def supply_favorites_badge(count)
    tag.span(count, id: "supplies_favorites_count", class: "rounded-full bg-amber-200 px-1.5 text-[11px] font-bold text-amber-900 sm:text-xs #{'hidden' if count.zero?}")
  end

  # The All list's Left column: just the number over the bar ("9", "~2" for an estimate), like the Total
  # at the bar's other end; a screen reader still gets the unit ("9 bottles")
  def supply_left_number(supply, forecast)
    count = forecast.on_hand_rounded
    number = forecast.estimated? && count.positive? ? "~#{number_with_delimiter(count)}" : number_with_delimiter(count)
    safe_join([ tag.span(number, aria: { hidden: true }), tag.span(supply_left(supply, forecast), class: "sr-only") ])
  end

  # "Total: 25 bottles" over the right end of the stock bar (the bar's full length); in the lists just
  # "Total: 25", the unit is right beside it. Nothing for an empty item nobody has bought yet
  def supply_total(supply, forecast, unit: true)
    total = forecast.full_stock
    return unless total.positive?

    tag.span(t("supplies.total", total: unit ? supply_count(supply, total) : number_with_delimiter(total)), class: "whitespace-nowrap text-gray-600 #{unit ? 'text-sm' : 'text-xs'} font-semibold")
  end

  def supply_badge(status)
    tag.span(t("supplies.status.#{status}"), class: "whitespace-nowrap rounded-full border-[1.5px] px-2 py-0.5 text-[11px] font-bold #{supply_tone(status, :card)} #{supply_tone(status, :ink)} #{supply_tone(status, :line)}")
  end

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
    prices = [ t("supplies.unit_price", price: supply_unit_price(purchase), unit: t("supplies.units.#{unit}_one")) ]
    if purchase.packed?
      prices << t("supplies.unit_price", price: supply_price(purchase.piece_price, purchase.currency), unit: t("supplies.units.#{purchase.pack_unit}_one"))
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

    t("supplies.units.#{sizes.first.last}", count: stocked.zip(sizes).sum { |brand, (size, _)| brand.left * size })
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
    whole = t("supplies.units.#{word}", count: packs)
    return whole if rest.zero?
    packs.zero? ? t("supplies.counted_in.open_only", rest:) : t("supplies.counted_in.open", packs: whole, rest:)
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

  # Which units have the pack size row ("It comes in … of …"): packs, boxes and bags
  def supply_pack_labels = Supply::PACKS.to_h { [ it, t("supplies.form.pack_size", unit: t("supplies.units.#{it}_one")) ] }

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

  # Parts joined with " · " where the line may break only after a dot, so a dot never starts a line.
  # Each text part stays whole (a store name, a price) unless listed in `wrap` (a long product name);
  # a part that is already HTML (another price line) keeps its own breaks. Nils are left out
  def supply_parts(parts, wrap: [])
    parts = parts.compact.map do |part|
      part.html_safe? || wrap.include?(part) ? part : tag.span(part, class: "whitespace-nowrap")
    end
    safe_join(parts, PART_SEPARATOR)
  end

  PART_SEPARATOR = "\u00A0· ".freeze

  # The one-line summary under a list item: the run-out and buy-by dates, expiry, or what to do next
  def supply_line(supply, forecast)
    if (expiring = forecast.expiring) && %i[expiring ok].include?(forecast.status)
      t("supplies.line.expiring", left: supply_count(supply, expiring.left_at_expiry), date: l(expiring.expires_on, format: :short))
    elsif forecast.out? && forecast.enough_data?
      t("supplies.line.out")
    elsif forecast.run_out_on && forecast.needs_buying?
      t("supplies.line.runs_out_buy_by", date: l(forecast.run_out_on, format: :short), buy_by: l([ forecast.buy_by, forecast.today ].max, format: :short))
    elsif forecast.run_out_on
      t("supplies.line.runs_out", date: l(forecast.run_out_on, format: :short))
    elsif forecast.at_alert_level?
      t("supplies.line.at_alert_level", count: supply.alert_when_left)
    else
      t("supplies.line.not_enough_data", button: supply_used_one(supply))
    end
  end

  def supply_line_class(forecast) = forecast.status == :ok ? "text-gray-700" : supply_tone(forecast.status, :ink)

  # Opens in a dialog on a computer, as its own page on a phone (modal_link_controller)
  def modal_link_data = { controller: "modal-link", action: "click->modal-link#route" }

  # This page was loaded into the layout's "modal" frame (a dialog on a computer)
  def in_modal? = turbo_frame_request_id == "modal"

  # Cancel: closes the dialog, or goes back on its own page
  def modal_cancel(path)
    return cancel_link(path) unless in_modal?
    tag.button(type: "button", data: { action: "modal#close" }, class: "btn-press inline-flex cursor-pointer items-center gap-1.5 rounded-xl bg-amber-100 px-3.5 py-2 font-medium text-amber-900") do
      safe_join([ tag.span("✕", "aria-hidden": "true"), tag.span(t("records.form.cancel")) ])
    end
  end

  # "about 3 a week", or "about 1 every 5 days" for slower ones
  def supply_rate(supply, forecast) = supply_rate_text(supply, forecast.rate)

  # "about 7 bottles a week", "about 1 bottle every 12 days": a rate in units per day
  def supply_rate_text(supply, rate)
    per_week = rate * 7
    if per_week >= 1
      t("supplies.show.rate_week", amount: supply_count(supply, per_week.round))
    else
      t("supplies.show.rate_days", amount: supply_count(supply, 1), days: (1 / rate).round)
    end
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

  # History folded: the box in use by its brand alone, "Using Pantene Shampoo" (a name written
  # "brand, size" is cut at the first ", ", so it fits on a phone); with none left, the one used up
  # last, "Pantene Shampoo, 700ml · 24 of 24 bottles used"; with no box, the latest count
  def supply_history_summary(supply, history)
    group = history.groups.first
    if group&.finished?
      t("supplies.show.summary_finished", name: supply_group_name(supply, group), used_of: supply_group_used_of(supply, group))
    elsif group
      t("supplies.show.summary_using", name: supply_group_name(supply, group).split(", ", 2).first)
    elsif (count = history.unchanged.first)
      t("supplies.show.counted_line", left: supply_count(supply, count.level))
    else
      t("supplies.show.no_history")
    end
  end

  # History folded, at the right of the title: what's left in the box in use, "20 bottles left"; nil
  # when no box is in use (all used up, or no purchase yet)
  def supply_history_left(supply, history)
    group = history.groups.first
    t("supplies.show.left_line", left: supply_count(supply, group.left)) if group && !group.finished?
  end

  # "4 of 24 bottles used", or before any is used "2 bottles, none used yet"
  def supply_group_used_of(supply, group)
    return t("supplies.show.group_none_used", total: supply_count(supply, group.total)) if group.used.zero?
    t("supplies.show.group_used_of", used: group.used, total: supply_count(supply, group.total))
  end

  # An earlier day's Used lines in a History box, as one line: what they added up to, and what was left
  # after the last of them (`changes` newest first)
  DayUse = Data.define(:day, :changes) do
    def used = changes.sum { -it.amount }
    def left = changes.first.left
  end

  # A History box's lines, newest first: today every tap keeps its own line (with the time), and on an
  # earlier day two or more Used lines in a row become one DayUse. Restocks, finds and counts stay as
  # they are
  def supply_history_entries(group, today = Date.current)
    used = ->(change) { change.event.is_a?(SupplyCount) && supply_change_kind(group, change) == :used }
    group.changes.slice_when { |newer, older| !(used.(newer) && used.(older) && newer.event.at.to_date == older.event.at.to_date) }
         .flat_map { |run| run.size > 1 && run.first.event.at.to_date != today ? [ DayUse.new(day: run.first.event.at.to_date, changes: run) ] : run }
  end

  # A DayUse's line: "Used 3 · 14 bottles left", as one Used line would say it
  def supply_day_use_line(supply, group, day_use)
    supply_change_line(supply, group, Supplies::Brands::Change.new(event: day_use.changes.first.event, amount: -day_use.used, left: day_use.left))
  end

  # The day at the start of a History line, in a column wide enough for it on one line: "Nov 28" fits
  # 3.5rem, "11月28日" needs 4.75rem
  def supply_day_column = I18n.locale.to_s.start_with?("zh") ? "w-19" : "w-14"

  # A History box's name: its brand, or the item's own name when none was given
  def supply_group_name(supply, group) = group.named? ? group.key : supply.name

  # A History box's tag: In use (the one to use first), In stock, or Used up Nov 22
  def supply_group_state(group, index)
    return t("supplies.show.group_finished", date: l(group.finished_at.to_date, format: :supply_day)) if group.finished?
    index.zero? ? t("supplies.show.group_in_use") : t("supplies.show.group_in_stock")
  end

  # Where a History box came from: "Bought Nov 21 · +24 bottles · NT$530 · Costco · expires Jul 24, 2027",
  # or for stock no purchase explains "On hand Nov 1 · no purchase logged"
  def supply_group_source(supply, group)
    purchase = group.purchase
    return t("supplies.show.no_purchase_source", date: l(group.counted_at.to_date, format: :supply_day)) unless purchase

    safe_join([ t("supplies.show.bought_on", date: l(purchase.purchased_on, format: :supply_day)), "+#{supply_count(supply, purchase.quantity)}",
                supply_cost(purchase), purchase.store.presence,
                (t("supplies.show.expires", date: l(purchase.expires_on, format: :supply_date)) if purchase.expires_on) ].compact, " · ")
  end

  # The badge on a History line: −1, −2, +3
  def supply_change_amount(change) = change.amount.negative? ? "−#{-change.amount}" : "+#{change.amount}"

  # What a History line under its box says happened, from a count (a purchase's own line, "Counted 4
  # when buying more", is :before_purchase):
  # :used      a −1 tap, or a typed count that went down
  # :restocked a count that went up the day this box was bought or logged: the stock just bought
  # :on_hand   the count a box with no purchase started from
  # :found     any other count that went up (two more turned up in the cupboard)
  def supply_change_kind(group, change)
    event = change.event
    return :before_purchase if event.is_a?(SupplyPurchase)
    return :used if change.amount.negative?

    if (purchase = group.purchase)
      day = event.at.to_date
      day.in?([ purchase.purchased_on, purchase.at.to_date ]) ? :restocked : :found
    else
      group.changes.last.equal?(change) ? :on_hand : :found
    end
  end

  # History › fix a −1, under each box: "Bought Nov 21 · expires Dec 31, 2027 · 3 packs left that day"
  def supply_fix_choice_note(supply, choice)
    purchase = choice.purchase
    parts = purchase ? [ t("supplies.show.bought_on", date: l(purchase.purchased_on, format: :supply_day)),
                         (t("supplies.show.expires", date: l(purchase.expires_on, format: :supply_date)) if purchase.expires_on) ]
                     : [ t("supplies.fix.no_purchase") ]
    (parts.compact + [ t("supplies.fix.left_then", left: supply_count(supply, choice.left)) ]).join(" · ")
  end

  # A History line under its box, what happened then what this box had left: "Used 1 · 20 bottles
  # left", "Restocked 6 · 7 packs left", "Found 2 · 9 packs left", "On hand: 5 rolls"; "Counted 4
  # when buying more" for a purchase's count, with its badge; the one that took the last of it says so
  def supply_change_line(supply, group, change)
    kind = supply_change_kind(group, change)
    text =
      case kind
      when :before_purchase then t("supplies.show.before_purchase_line", left: supply_count(supply, change.event.left_before))
      when :on_hand then t("supplies.show.on_hand_line", left: supply_count(supply, change.left))
      else t("supplies.show.#{kind}_line", count: change.amount.abs)
      end
    tail =
      if change.amount.negative? && change.left.zero?
        t("supplies.show.last_ones", count: -change.amount, left: supply_count(supply, -change.amount))
      elsif kind.in?(%i[used restocked found])
        t("supplies.show.left_line", left: supply_count(supply, change.left))
      end
    [ text, tail ].compact.join(" · ")
  end


  # Where to buy folded: one brand "Cheapest at Costco: NT$289/bottle"; several, the price range from
  # the cheapest brand to the dearest (each at its cheapest) and how many there are:
  # "NT$7.0 – 8.6/piece · 4 brands · 2 stores"
  def supply_buy_summary(supply, where)
    return t("supplies.show.no_purchases") unless where.any?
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
    t("supplies.unit_price", price:, unit: t("supplies.units.#{unit}_one"))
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
    t("supplies.show.more_a", price: supply_price(more, entry.currency), unit: t("supplies.units.#{unit}_one"))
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

  # A filter on Supplies › All: a switch. Chosen it is blue with a ✕, and its link leads to the list
  # without it; otherwise the link adds it to the ones already chosen
  # category: a supply category's chip, in its colour (a light fill; filled in when chosen).
  # group_start: the first of the next colour, a little further from the one before it
  def supply_filter_chip(label, path, chosen:, count: nil, category: nil, group_start: false)
    tone = if category
      look = supply_category_tone(category)
      chosen ? "#{look[:edge]} #{look[:solid]} font-bold text-[#fff] dark:brightness-[0.85]" : "#{look[:line]} #{look[:fill]} #{look[:ink]} font-semibold dark:brightness-[0.85]"
    else
      chosen ? "border-blue-700 bg-blue-100 font-bold text-blue-900" : "border-(--card-line) bg-white font-semibold"
    end
    link_to path, class: "inline-flex min-h-9 items-center gap-1 rounded-full border-2 px-3 text-sm #{tone} #{'ml-2' if group_start}", "aria-current": (chosen ? "true" : nil) do
      parts = [ tag.span(label) ]
      parts << tag.span(count, class: "font-extrabold") if count
      if chosen
        parts << tag.svg(tag.path(d: "M6 6l12 12M18 6L6 18"), class: "h-4 w-4", viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
                         "stroke-width": "2.6", "stroke-linecap": "round", "aria-hidden": "true")
        parts << tag.span(t("supplies.index.chosen"), class: "sr-only")
      end
      safe_join(parts, " ")
    end
  end

  # The languages this ledger is read in: what each member chose in My Account, and the one on screen
  def ledger_locales
    @ledger_locales ||= (Current.household.memberships.includes(:user).filter_map { it.user.locale.presence } + [ I18n.locale.to_s ]).uniq
  end

  # "zh-TW" or "en" when a supply category has no name in a language the ledger is read in
  def supply_category_missing_name(category) = category.missing_locale.then { it if ledger_locales.include?(it) }
end
