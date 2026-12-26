require "test_helper"

class SupplyCategoriesTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    SupplyCategory.seed(@home)
    sign_in_as users(:alex)
  end

  def category(key) = @home.supply_categories.find_by!(key:)

  SELECT = "select[name='supply[supply_category_id]']".freeze

  test "the item form lists the ledger's categories and ends with New category; naming one saves it with the item" do
    get new_household_supply_path(@home)
    assert_select "label[for=supply_supply_category_id]", "類別"
    assert_select "#{SELECT} option", 7
    assert_select "#{SELECT} option[selected]", "其他"
    assert_select "#{SELECT} option:last-child[value=new]", "＋ 新增類別…"
    assert_select "div[data-controller~=new-category] div[data-new-category-target=field][hidden] input[name=new_category_name]:not([required])"

    assert_difference -> { @home.supply_categories.count } => 1, -> { @home.supplies.count } => 1 do
      post household_supplies_path(@home), params: { new_category_name: "  洗髮精 ", supply: { name: "Lux", supply_category_id: "new", unit: "bottle", level: 2 } }
    end
    shampoo = @home.supply_categories.find_by!(name_zh: "洗髮精")
    assert_equal [ nil, false, 6 ], [ shampoo.key, shampoo.perishable, shampoo.position ]
    assert_equal shampoo, @home.supplies.find_by!(name: "Lux").category
    follow_redirect!
    assert_select "p", /瓶 · 洗髮精/

    # the next item can pick it; typing its name again (any case, either language) uses it, not a second one
    get new_household_supply_path(@home)
    assert_select "#{SELECT} option[value='#{shampoo.id}']", "洗髮精"
    shampoo.update!(name_en: "Shampoo")
    assert_no_difference -> { @home.supply_categories.count } do
      post household_supplies_path(@home), params: { new_category_name: "shampoo", supply: { name: "Pantene", supply_category_id: "new", unit: "bottle", level: 1 } }
    end
    assert_equal shampoo, @home.supplies.find_by!(name: "Pantene").category
  end

  test "New category with no name or one too long saves nothing and keeps what was typed; an item that isn't saved leaves no category" do
    nothing = [ -> { @home.supply_categories.count }, -> { @home.supplies.count } ]
    assert_no_difference nothing do
      post household_supplies_path(@home), params: { new_category_name: " ", supply: { name: "Lux", supply_category_id: "new", unit: "bottle", level: 2 } }
    end
    assert_response :unprocessable_content
    assert_select "li", "請輸入新類別的名稱。"
    assert_select "#{SELECT} option[selected][value=new]"
    assert_select "div[data-new-category-target=field]:not([hidden]) input[name=new_category_name][required]"

    assert_no_difference nothing do
      post household_supplies_path(@home), params: { new_category_name: "長" * 41, supply: { name: "Lux", supply_category_id: "new", unit: "bottle", level: 2 } }
    end
    assert_response :unprocessable_content
    assert_select "input[name=new_category_name][value=?]", "長" * 41

    assert_no_difference nothing do
      post household_supplies_path(@home), params: { new_category_name: "洗髮精", supply: { name: "", supply_category_id: "new", unit: "bottle", level: 2 } }
    end
    assert_response :unprocessable_content
    assert_select "input[name=new_category_name][value=洗髮精]"
  end

  test "edit moves an item to another category or a new one; an archived category stays only on the items in it" do
    item = @home.supplies.create!(name: "Lux", kind: "toiletries", unit: "bottle", level: 1)
    get edit_household_supply_path(@home, item)
    assert_select "#{SELECT} option[selected]", "盥洗用品"
    patch household_supply_path(@home, item), params: { supply: { name: "Lux", supply_category_id: category("cleaning").id, unit: "bottle" } }
    assert_equal "cleaning", item.reload.category.key
    patch household_supply_path(@home, item), params: { new_category_name: "洗髮精", supply: { name: "Lux", supply_category_id: "new", unit: "bottle" } }
    shampoo = @home.supply_categories.find_by!(name_zh: "洗髮精")
    assert_equal shampoo, item.reload.category
    patch household_supply_path(@home, item), params: { new_category_name: "", supply: { name: "Lux 2", supply_category_id: "new", unit: "bottle" } }
    assert_response :unprocessable_content
    assert_equal "Lux", item.reload.name

    shampoo.update!(archived_at: Time.current)
    get new_household_supply_path(@home)
    assert_select "#{SELECT} option", text: "洗髮精", count: 0
    get edit_household_supply_path(@home, item)
    assert_select "#{SELECT} option[selected]", "洗髮精"
    get household_supply_path(@home, item)
    assert_select "p", /洗髮精/
    # naming an archived category on the form brings it back
    post household_supplies_path(@home), params: { new_category_name: "洗髮精", supply: { name: "Pantene", supply_category_id: "new", unit: "bottle", level: 1 } }
    assert_nil shampoo.reload.archived_at
  end

  test "another ledger's category is refused on an item" do
    theirs = SupplyCategory.for_key(households(:parents), "kitchen")
    assert_no_difference -> { Supply.count } do
      post household_supplies_path(@home), params: { supply: { name: "X", supply_category_id: theirs.id, unit: "piece", level: 1 } }
    end
    assert_response :unprocessable_content
  end

  test "a scanned product starts in the starting category the lookup guessed, renamed or not, or in Other once that was archived" do
    ProductLookup.create!(code: "7394376616228", source: "open_food_facts", name: "燕麥奶", kind_guess: "food_drink", fetched_at: Time.current)
    scan = -> { get scan_barcode_household_supplies_path(@home, code: "7394376616228"); follow_redirect! }
    scan.call
    assert_select "#{SELECT}.bg-green-50 option[selected]", "食品飲料"
    category("food_drink").update!(name_zh: "吃的喝的")
    scan.call
    assert_select "#{SELECT} option[selected]", "吃的喝的"
    category("food_drink").update!(archived_at: Time.current)
    scan.call
    assert_select "#{SELECT} option[selected]", "其他"
  end

  test "Settings › Categories lists the supply categories: add, rename, archive one with items, delete an empty one; Other always stays" do
    @home.supplies.create!(name: "Paper", kind: "toiletries", unit: "roll", level: 1)
    toiletries, kitchen, other = %w[toiletries kitchen other].map { category(it) }
    get household_categories_path(@home)
    assert_select "section#supplies h2", /日用品/
    assert_select "section#supplies > ul > li", 6
    assert_select "section#supplies li", text: /盥洗用品 \/ Toiletries\s+1 個品項/
    assert_select "section#supplies li", text: /食品飲料 \/ Food & drink\s+沒有品項 · 到期前一週提醒/
    assert_select "section#supplies li", text: /其他 \/ Other\s+沒有品項 · 固定保留/
    assert_select "section#supplies a[href=?]", new_household_supply_category_path(@home)
    assert_select "section#supplies form[action=?]", archive_household_supply_category_path(@home, toiletries)
    assert_select "section#supplies form[action=?] input[name=_method][value=delete]", household_supply_category_path(@home, kitchen)
    assert_select "section#supplies a[href=?]", edit_household_supply_category_path(@home, other)
    assert_select "section#supplies form[action*='/#{other.id}']", 0

    get new_household_supply_category_path(@home)
    assert_select "input[name='supply_category[name_zh]']:not([required])"
    assert_select "input[type=checkbox][name='supply_category[perishable]']"
    post household_supply_categories_path(@home), params: { supply_category: { name_zh: "洗面乳", name_en: "Face wash", perishable: "1" } }
    assert_redirected_to household_categories_path(@home, anchor: "supplies")
    face = @home.supply_categories.find_by!(name_zh: "洗面乳")
    assert_equal [ "Face wash", true, 6, nil ], [ face.name_en, face.perishable, face.position, face.key ]
    post household_supply_categories_path(@home), params: { supply_category: { name_zh: "洗面乳" } }
    assert_response :unprocessable_content

    get edit_household_supply_category_path(@home, toiletries)
    assert_select "input[name='supply_category[name_zh]'][value=盥洗用品]"
    patch household_supply_category_path(@home, toiletries), params: { supply_category: { name_zh: "浴室用品", name_en: "Bathroom", perishable: "0" } }
    assert_equal [ "浴室用品", "Bathroom", "toiletries" ], toiletries.reload.then { [ it.name_zh, it.name_en, it.key ] }
    patch household_supply_category_path(@home, toiletries), params: { supply_category: { name_zh: "", name_en: "" } }
    assert_response :unprocessable_content
    assert_equal "浴室用品", toiletries.reload.name_zh

    delete household_supply_category_path(@home, toiletries)
    assert_match "封存", flash[:alert]
    assert SupplyCategory.exists?(toiletries.id), "it has an item"
    post archive_household_supply_category_path(@home, toiletries)
    assert toiletries.reload.archived_at
    get household_categories_path(@home)
    assert_select "section#supplies li.text-gray-400", text: /浴室用品.*已封存/m
    get household_supplies_path(@home, tab: "all")
    assert_select "main li", text: /Paper.*浴室用品/m, count: 1
    post archive_household_supply_category_path(@home, toiletries)
    assert_nil toiletries.reload.archived_at
    delete household_supply_category_path(@home, kitchen)
    assert_not SupplyCategory.exists?(kitchen.id)

    patch household_supply_category_path(@home, other), params: { supply_category: { name_zh: "雜項", name_en: "Misc" } }
    assert_equal "雜項", other.reload.name_zh
    post archive_household_supply_category_path(@home, other)
    assert_response :forbidden
    delete household_supply_category_path(@home, other)
    assert_response :forbidden
    assert_nil other.reload.archived_at
  end

  test "a category named on the item form is saved in the language the person uses" do
    users(:alex).update!(locale: "en")
    get new_household_supply_path(@home)
    assert_select "p", /as the category's English name/
    post household_supplies_path(@home), params: { new_category_name: "Shampoo", supply: { name: "Lux", supply_category_id: "new", unit: "bottle", level: 1 } }
    shampoo = @home.supplies.find_by!(name: "Lux").category
    assert_equal [ nil, "Shampoo" ], [ shampoo.name_zh, shampoo.name_en ]

    # someone reading in Chinese sees the one name it has, and names their own in Chinese
    users(:alex).update!(locale: "zh-TW")
    get new_household_supply_path(@home)
    assert_select "#{SELECT} option[value='#{shampoo.id}']", "Shampoo"
    assert_select "p", /存成類別的中文名稱/
    post household_supplies_path(@home), params: { new_category_name: "洗面乳", supply: { name: "Perfect Whip", supply_category_id: "new", unit: "piece", level: 1 } }
    face = @home.supplies.find_by!(name: "Perfect Whip").category
    assert_equal [ "洗面乳", nil ], [ face.name_zh, face.name_en ]
    get household_supplies_path(@home, tab: "all")
    assert_select "nav[aria-label=篩選] a.rounded-full", text: /Shampoo/
    assert_select "nav[aria-label=篩選] a.rounded-full", text: /洗面乳/
  end

  test "Settings: a category with one name gets a tag to add the other, only for a language the ledger is read in" do
    shampoo = SupplyCategory.named(@home, "Shampoo", locale: :en)
    face = SupplyCategory.named(@home, "洗面乳")
    get household_categories_path(@home)
    assert_select "section#supplies li", text: /\A\s*Shampoo\s+沒有品項/
    assert_select "section#supplies a[href=?]", edit_household_supply_category_path(@home, shampoo), text: "補上中文名稱"
    assert_select "section#supplies a", text: "補上英文名稱", count: 0, message: "nobody reads this ledger in English"

    users(:google_only).update!(locale: "en") # a member, here a viewer, who chose English
    get household_categories_path(@home)
    assert_select "section#supplies a[href=?]", edit_household_supply_category_path(@home, face), text: "補上英文名稱"
    assert_select "section#supplies a", text: /補上/, count: 2

    get edit_household_supply_category_path(@home, shampoo)
    assert_select "input[name='supply_category[name_zh]'].bg-amber-50"
    assert_select "input[name='supply_category[name_en]'][value=Shampoo]:not(.bg-amber-50)"
    assert_select "p", /使用 繁體中文 的人會看到「Shampoo」/
    get edit_household_supply_category_path(@home, @home.supply_categories.find_by!(key: "kitchen"))
    assert_select "input.bg-amber-50", 0
    get new_household_supply_category_path(@home)
    assert_select "input.bg-amber-50", 0

    patch household_supply_category_path(@home, shampoo), params: { supply_category: { name_zh: "洗髮精", name_en: "Shampoo" } }
    get household_categories_path(@home)
    assert_select "section#supplies li", text: /洗髮精 \/ Shampoo/
    assert_select "section#supplies a", text: /補上/, count: 1

    sign_in_as users(:google_only)
    get household_categories_path(@home)
    assert_select "section#supplies a", text: /補上/, count: 0, message: "a viewer can't edit, so gets no tag"
  end

  test "Settings: a name in either language is enough, none is refused, and a name the ledger already has is refused" do
    post household_supply_categories_path(@home), params: { supply_category: { name_zh: "", name_en: "Pet" } }
    assert_redirected_to household_categories_path(@home, anchor: "supplies")
    pet = @home.supply_categories.find_by!(name_en: "Pet")
    assert_nil pet.name_zh

    post household_supply_categories_path(@home), params: { supply_category: { name_zh: " ", name_en: "" } }
    assert_response :unprocessable_content
    assert_select "li", "請至少輸入一種語言的名稱。"
    post household_supply_categories_path(@home), params: { supply_category: { name_zh: "pet" } }
    assert_response :unprocessable_content
    post household_supply_categories_path(@home), params: { supply_category: { name_en: "廚房用品" } }
    assert_response :unprocessable_content

    patch household_supply_category_path(@home, pet), params: { supply_category: { name_zh: "寵物用品", name_en: "" } }
    assert_equal [ "寵物用品", nil ], pet.reload.then { [ it.name_zh, it.name_en ] }
  end

  test "Settings: a category gets a colour others can share; each person switches their own palette between Earthy and Clear" do
    face = SupplyCategory.named(@home, "洗面乳")
    get edit_household_supply_category_path(@home, face)
    assert_select "fieldset legend", "大家看到的顏色"
    assert_select "input[type=radio][name='supply_category[color]']", 11
    assert_select "input[type=radio][name='supply_category[color]'][value=''][checked]"
    assert_select "label", text: /石板藍\s+也用在：盥洗用品/
    assert_select "label", text: /梅紫\s+還沒有類別使用/
    assert_select "label", text: /摩卡棕\s+還沒有類別使用/
    patch household_supply_category_path(@home, face), params: { supply_category: { color: "blue" } }
    assert_equal "blue", face.reload.color
    get edit_household_supply_category_path(@home, category("toiletries"))
    assert_select "label", text: /石板藍\s+也用在：洗面乳/
    patch household_supply_category_path(@home, face), params: { supply_category: { color: "red" } }
    assert_response :unprocessable_content

    dots = "section#supplies li > div > span:first-child > span.rounded-full"
    get household_categories_path(@home)
    assert_select "section#supplies button[aria-pressed=true]", text: /大地色/
    assert_select "#{dots}.bg-\\[\\#46657f\\]", 2, "Toiletries and Face Wash have Slate's dot"
    patch supply_palette_path, params: { palette: "clear" }, headers: { "Referer" => household_categories_url(@home) }
    assert_redirected_to household_categories_url(@home)
    assert_equal "clear", users(:alex).reload.supply_palette
    get household_categories_path(@home)
    assert_select "section#supplies button[aria-pressed=true]", text: /明亮色/
    assert_select "#{dots}.bg-\\[\\#0369a1\\]", 2
    get edit_household_supply_category_path(@home, face)
    assert_select "label", text: /天藍\s+也用在：盥洗用品/
    patch household_supply_category_path(@home, face), params: { supply_category: { color: "brown" } }
    assert_equal "brown", face.reload.color
    patch supply_palette_path, params: { palette: "neon" }
    assert_equal "clear", users(:alex).reload.supply_palette
    get account_section_path(:theme)
    assert_select "#supply_palette button[aria-pressed=true]", text: /明亮色/

    # someone else's palette is their own, viewers too
    sign_in_as users(:google_only)
    get household_categories_path(@home)
    assert_select "section#supplies button[aria-pressed=true]", text: /大地色/
    patch supply_palette_path, params: { palette: "clear" }
    assert_equal "clear", users(:google_only).reload.supply_palette
    patch supply_palette_path, params: { palette: "earthy" }
    assert_equal [ "earthy", "clear" ], [ users(:google_only).reload.supply_palette, users(:alex).reload.supply_palette ]
  end

  test "Your colour: anyone, viewers too, gives a category a colour only they see; Same as everyone goes back" do
    face = SupplyCategory.named(@home, "洗面乳").tap { it.update!(color: "blue") }
    pet = SupplyCategory.named(@home, "寵物用品").tap { it.update!(color: "purple") }
    { "Pods" => face, "Litter" => pet, "Paper" => category("toiletries") }.each { |name, kind| @home.supplies.create!(name:, category: kind, unit: "piece", level: 1) }
    chips = -> { css_select("nav[aria-label=篩選] a.rounded-full").map { it.text.squish } }

    sign_in_as users(:google_only) # a viewer
    get household_categories_path(@home)
    assert_select "section#supplies a[href=?]", edit_household_supply_category_my_color_path(@home, pet), text: /我的顏色/
    assert_select "section#supplies a[href=?]", edit_household_supply_category_path(@home, pet), 0
    get edit_household_supply_category_my_color_path(@home, pet)
    assert_select "p", /其他人看到的是梅紫/
    assert_select "input[type=radio][name=color]", 11
    assert_select "input[type=radio][name=color][value=same][checked]"
    patch household_supply_category_my_color_path(@home, pet), params: { color: "brown" }
    assert_redirected_to household_categories_path(@home, anchor: "supplies")
    assert_equal "brown", users(:google_only).supply_category_colors.find_by!(supply_category: pet).color
    assert_equal "purple", pet.reload.color, "the category's own colour doesn't change"
    get household_categories_path(@home)
    assert_select "section#supplies li", text: /寵物用品.*你看到的是摩卡棕/m
    get household_supplies_path(@home, tab: "all")
    assert_select "main li span.rounded-full.bg-\\[\\#eee7e1\\]", text: "寵物用品"
    # moving Face Wash to Mocha too puts it with Pet, for this person only
    patch household_supply_category_my_color_path(@home, face), params: { color: "brown" }
    get household_supplies_path(@home, tab: "all")
    assert_equal %w[盥洗用品 洗面乳 寵物用品], chips.()
    assert_select "nav[aria-label=篩選] a.ml-2", 1, "Toiletries in Slate, then Face Wash and Pet in Mocha"
    patch household_supply_category_my_color_path(@home, pet), params: { color: "red" }
    assert_response :unprocessable_content
    assert_select "p", "請選一個顏色。"

    sign_in_as users(:alex)
    get household_supplies_path(@home, tab: "all")
    assert_equal %w[盥洗用品 洗面乳 寵物用品], chips.()
    assert_select "nav[aria-label=篩選] a.ml-2", 1, "Toiletries and Face Wash in Slate, Pet in Plum: their own colours aren't mine"
    assert_select "main li span.rounded-full.bg-\\[\\#ece6f1\\]", text: "寵物用品"

    sign_in_as users(:google_only)
    patch household_supply_category_my_color_path(@home, pet), params: { color: "same" }
    assert_nil users(:google_only).supply_category_colors.find_by(supply_category: pet)
    theirs = SupplyCategory.for_key(households(:parents), "kitchen")
    sign_in_as users(:alex)
    get edit_household_supply_category_my_color_path(@home, theirs)
    assert_response :not_found
  end

  test "the All tab groups the category chips by colour, in Settings order, grey ones last; rows and cards show the category in its colour" do
    face = SupplyCategory.named(@home, "洗面乳").tap { it.update!(color: "blue") }
    pet = SupplyCategory.named(@home, "寵物用品")
    { "Paper" => category("toiletries"), "Bleach" => category("cleaning"), "Pods" => face, "Litter" => pet, "Foil" => category("kitchen") }.each do |name, kind|
      @home.supplies.create!(name:, category: kind, unit: "piece", level: 0)
    end
    get household_supplies_path(@home, tab: "all")
    assert_equal %w[盥洗用品 洗面乳 清潔用品 廚房用品 寵物用品], css_select("nav[aria-label=篩選] a.rounded-full").map { it.text.squish }
    assert_select "nav[aria-label=篩選] a.ml-2", 3, "Cleaning, Kitchen and the grey one each start a group"
    assert_select "nav[aria-label=篩選] a.bg-\\[\\#e6eef5\\]", 2
    assert_select "main li span.rounded-full.bg-\\[\\#e6eef5\\]", text: "洗面乳"
    get household_supplies_path(@home, tab: "all", category: [ face.id ])
    assert_select "nav[aria-label=篩選] a[aria-current=true].bg-\\[\\#46657f\\]", text: /洗面乳/
    litter = @home.supplies.find_by!(name: "Litter")
    litter.favorites.create!(user: users(:alex))
    get household_supplies_path(@home, tab: "favorites")
    assert_select "li#card_supply_#{litter.id} span.rounded-full.bg-\\[\\#f3f4f6\\]", text: "寵物用品"
  end

  test "a viewer sees the supply categories but can't change them, and another ledger's aren't found" do
    kitchen = category("kitchen")
    sign_in_as users(:google_only)
    get household_categories_path(@home)
    assert_select "section#supplies > ul > li", 6
    assert_select "section#supplies a", 6, "only Your colour, one per category"
    assert_select "section#supplies a[href*=my_color]", 6
    assert_select "section#supplies form[action=?]", supply_palette_path, 2
    get new_household_supply_category_path(@home)
    assert_response :forbidden
    post household_supply_categories_path(@home), params: { supply_category: { name_zh: "洗面乳" } }
    assert_response :forbidden
    patch household_supply_category_path(@home, kitchen), params: { supply_category: { name_zh: "X" } }
    assert_response :forbidden
    post archive_household_supply_category_path(@home, kitchen)
    assert_response :forbidden
    delete household_supply_category_path(@home, kitchen)
    assert_response :forbidden
    assert_equal [ "廚房用品", nil ], kitchen.reload.then { [ it.name_zh, it.archived_at ] }

    sign_in_as users(:alex)
    theirs = SupplyCategory.for_key(households(:parents), "kitchen")
    patch household_supply_category_path(@home, theirs), params: { supply_category: { name_zh: "X" } }
    assert_response :not_found
  end
end
