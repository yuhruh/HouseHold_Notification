# Supply category colors: the palettes, pills, dots and category groups
module SupplyColorsHelper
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
    tag.span(category.name, title: category.name, class: "inline-block min-w-0 max-w-full truncate rounded-full border-[1.5px] px-2 text-xs leading-[18px] font-bold align-middle #{look[:fill]} #{look[:line]} #{look[:ink]} dark:brightness-[0.85]")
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

  # The languages this ledger is read in: what each member chose in My Account, and the one on screen
  def ledger_locales
    @ledger_locales ||= (Current.household.memberships.includes(:user).filter_map { it.user.locale.presence } + [ I18n.locale.to_s ]).uniq
  end

  # "zh-TW" or "en" when a supply category has no name in a language the ledger is read in
  def supply_category_missing_name(category) = category.missing_locale.then { it if ledger_locales.include?(it) }
end
