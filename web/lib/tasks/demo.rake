namespace :demo do
  desc "Create (or reset) a demo account with a sample household for someone to try (DEMO_EMAIL, DEMO_PASSWORD optional)"
  task create: :environment do
    email = ENV.fetch("DEMO_EMAIL", "demo@example.com").strip.downcase
    password = ENV["DEMO_PASSWORD"].presence || SecureRandom.alphanumeric(12)

    user = User.find_by(email_address: email)
    if user
      # Only households the demo user has to themselves are wiped; anything shared is left alone
      user.memberships.includes(:household).each do |membership|
        household = membership.household
        next unless membership.role == "owner" && household.memberships.count == 1
        Households::Purge.call(household, actor: user)
      end
      user.sessions.destroy_all
      user.identities.destroy_all
      user.update!(demo: true, display_name: "Demo", password:, password_confirmation: password, seen_tips: [], last_household: nil, avatar: nil)
    else
      user = User.create!(demo: true, email_address: email, email_confirmed_at: Time.current, display_name: "Demo",
        password:, password_confirmation: password, time_zone: User::DEFAULT_TIME_ZONE)
    end

    home = Households::Create.call(user:, params: { name: "Demo Home", default_currency: "TWD" })
    raise "Couldn't create the household: #{home.errors.full_messages.to_sentence}" unless home.persisted?

    # The address doesn't take mail: reminders stay in the app. Its sign-in is published, so DemoGuard
    # keeps it from the account and household actions that would affect the next visitor
    NotificationPreference.create!(user:, household: home, email: false, web_push: false, bill_paid: false, supply_alert: false)

    Demo::Sample.call(home, user)

    puts <<~DONE
      Demo account ready
        Email:     #{email}
        Password:  #{password}
        Household: #{home.name} (#{home.records.count} records, #{home.supplies.count} supplies)
      Run again to reset it.
    DONE
  end
end

module Demo
  # Made-up bills, supplies and vehicles: a year of history, a few bills still to pay, upkeep and taxes
  module Sample
    module_function

    def call(home, user)
      cat = ->(type, zh) { home.categories.find_by!(record_type: type, name_zh: zh) }
      water, power, gas, fee = cat.("expense", "水費"), cat.("expense", "電費"), cat.("expense", "瓦斯費"), cat.("expense", "社區管理費")
      net = cat.("expense", "網路/電信")
      ac, filter = cat.("maintenance", "冷氣清洗"), cat.("maintenance", "濾網/濾芯更換")
      house_tax, land_tax = cat.("tax", "房屋稅"), cat.("tax", "地價稅")

      card = home.payment_methods.create!(name: "Credit card", kind: "card", last4: "1234", user:)
      bank = home.payment_methods.create!(name: "Bank transfer", kind: "bank", user:)

      today = home.today
      paid = ->(category, period, amount, paid_on, method = card) do
        paid_on = [ paid_on, today ].min
        home.records.create!(record_type: category.record_type, category:, period:, amount_required: amount,
          amount_paid: amount, paid_on:, due_on: paid_on + 3, payment_method: method, created_by: user)
      end
      month_period = ->(date) { Period.from_months(date.year, date.month, date.month) }

      gas_amounts = [ 612, 655, 590, 540, 470, 420, 380, 360, 395, 452, 520, 588 ]
      (1..12).each do |k|
        month = today.beginning_of_month << k
        paid.(fee, month_period.(month), 1500, month + 4, bank)
        paid.(gas, month_period.(month), gas_amounts[month.month - 1], month.next_month + 9) unless k == 1
        paid.(net, month_period.(month), 1199, month + 14)
      end

      # Two-month water and electricity; the latest period is still open
      last = today.prev_month
      open_start = Date.new(last.year, last.month.odd? ? last.month : last.month - 1, 1)
      power_by_month = { 1 => 980, 3 => 860, 5 => 1420, 7 => 2380, 9 => 1890, 11 => 1050 }
      (1..6).each do |k|
        start = open_start << (2 * k)
        period = Period.from_months(start.year, start.month, (start >> 1).month)
        paid.(water, period, 520 + (k * 37 % 90), (start >> 2) + 20)
        paid.(power, period, power_by_month.fetch(start.month, 1200), (start >> 2) + 18, bank)
      end
      open_period = Period.from_months(open_start.year, open_start.month, (open_start >> 1).month)
      home.records.create!(record_type: "expense", category: water, period: open_period, amount_required: 580,
        due_on: today - 3, created_by: user)
      home.records.create!(record_type: "expense", category: power, period: open_period, amount_required: 1536,
        due_on: today + 10, payable_from: today - 5, created_by: user)
      home.records.create!(record_type: "expense", category: gas, period: month_period.(last), amount_required: 498, created_by: user)

      year = today.year
      paid.(house_tax, Period.from_months(year, 1, 12), 4200, Date.new(year, 5, 28), bank)
      paid.(ac, Period.from_months(year, 6, 6), 3600, Date.new(year, 6, 12), bank)
      home.records.create!(record_type: "tax", category: land_tax, period: Period.from_months(year, 1, 12), amount_required: 3280,
        due_on: Date.new(year, 11, 30) < today ? today + 20 : Date.new(year, 11, 30), created_by: user)
      home.records.create!(record_type: "maintenance", category: filter, period: month_period.(today),
        amount_required: 925, due_on: today + 14, created_by: user)

      # Supplies: Dish soap and Oat milk running low, the rest fine
      supply = ->(key, name, unit, level, days_each) do
        home.supplies.create!(category: SupplyCategory.for_key(home, key), name:, unit:, level:, level_at: Time.current,
          guess_days_per_unit: days_each, created_by: user)
      end
      supply.("toiletries", "Toilet paper", "roll", 3, 4)
      supply.("toiletries", "Shampoo", "bottle", 2, 30)
      supply.("cleaning", "Dish soap", "bottle", 1, 25)
      supply.("kitchen", "Trash bags", "pack", 2, 20)

      # Oat milk has a History: 12 bought 9 days ago, three Used 1 since, and yesterday a Used 3
      # (from "Used 1 bottle ▾"), so the forecast has readings and History shows "Used 3"
      milk = supply.("food_drink", "Oat milk", "bottle", 0, 2)
      Supplies::LogPurchase.call(milk, { quantity: 12, total_price: 780, store: "Costco", purchased_on: today - 9, left_before: 0,
        stocked_at: 9.days.ago }, user:)
      [ [ 7, 1 ], [ 5, 1 ], [ 3, 1 ], [ 1, 3 ] ].inject(12) do |left, (days_ago, used)|
        milk.counts.create!(level: left - used, used_one: true, used_count: used, counted_at: days_ago.days.ago, created_by: user)
        left - used
      end
      Supplies::StockChanged.call(milk)

      vehicles(home, user, card)
      spending(home, user, card)
    end

    # Spending: the demo person's own lunches, coffee and MRT on weekdays since January, with a haircut every
    # six weeks, some shopping each month and a few evenings out, so the Spending calendar and Expense
    # Analysis (My spending, Bills + my spending: by month and by kind) have a whole year to show. Some
    # rows carry a Note. Names in the notes are made up
    def spending(home, user, card)
      today = home.today
      SpendingKind.seed_for(user, home)
      kinds = home.spending_kinds.where(user:).index_by(&:name_zh)
      rows = []
      add = ->(days_ago, amount, kind, note, method = nil, memo: nil) do
        rows << { household_id: home.id, user_id: user.id, spending_kind_id: kinds.fetch(kind).id, spent_on: today - days_ago,
                  amount:, note:, memo:, payment_method_id: method&.id, currency: home.default_currency }
      end
      (0...today.yday).each do |days_ago|
        day = today - days_ago
        add.(days_ago, [ 95, 110, 120, 135 ][days_ago % 4], "餐飲", "Lunch") if day.on_weekday?
        add.(days_ago, 65, "餐飲", "Coffee") if days_ago.even? && !day.sunday?
        add.(days_ago, 35, "交通", "MRT") if day.on_weekday? && days_ago % 3 != 2
        add.(days_ago, 500, "剪髮", "Haircut") if days_ago % 42 == 33
      end
      # Each earlier month: something for the home and a dinner out, a little more in the summer and December
      (1..11).each do |back|
        month = today.beginning_of_month << back
        next if month.year != today.year
        days_ago = (today - (month + 11)).to_i
        add.(days_ago, [ 380, 520, 690, 450 ][back % 4] + (month.month.in?([ 7, 8 ]) ? 600 : 0), "購物", [ "Kitchen towels", "Shoes", "Bed sheets", "Phone case" ][back % 4], card)
        add.(days_ago - 6, [ 320, 460, 280 ][back % 3], "餐飲", "Dinner out")
      end
      add.(130, 1_200, "其他", "Concert tickets", card, memo: "Two tickets, row F. Ken pays me back NT$600.")
      add.(1, 500, "剪髮", "Haircut", memo: "Short layers this time. Ask for Lily again.")
      add.(1, 280, "餐飲", "Dinner out", memo: "Hot pot with the team after the year-end meeting.")
      add.(4, 1_600, "購物", "Winter jacket", card, memo: "20% off. Keep the receipt until January in case it doesn't fit.")
      add.(5, 890, "餐飲", "Birthday dinner", card, memo: "Amy's birthday, at the Italian place by the park.\nShe paid for drinks; my turn next time.")
      add.(19, 450, "購物", "Socks and towels", memo: "Towels for the guest bathroom.")
      add.(26, 150, "其他", "Movie", memo: "Matinee with Ken. Worth it.")
      now = Time.current
      Spending.insert_all!(rows.map { it.merge(created_at: now, updated_at: now) })
    end

    # Vehicles: a car and a scooter with about three months of fill-ups, a card discount on most and one
    # top-up, so km/L, the side-by-side bars and the price ▲▼ all have something to show. Made-up plates
    def vehicles(home, user, card)
      today = home.today
      car = home.vehicles.create!(kind: "car", brand: "Toyota", model: "Corolla Altis", year: 2019, plate: "ABC-1234", fuel: "95",
        tank_litres: 50, start_odometer: 40_300, position: 1)
      scooter = home.vehicles.create!(kind: "scooter", brand: "Yamaha", model: "Cygnus Gryphus", year: 2022, plate: "XYZ-567", fuel: "92",
        tank_litres: 6.1, start_odometer: 11_200, position: 2)
      fill = ->(vehicle, days_ago, odometer, litres, price, discount: 1, full: true, station: "Riverside station") do
        home.fill_ups.create!(vehicle:, filled_on: today - days_ago, odometer:, fuel: vehicle.fuel, litres:, unit_price: price,
          discount_mode: "per_litre", discount_value: discount, discount_kind: ("Credit card" if discount), full_tank: full,
          station:, payment_method: card, filled_by: user, created_by: user)
      end
      fill.(car, 88, 40_660, 25.8, 30.6)
      fill.(car, 74, 41_020, 24.9, 30.9)
      fill.(car, 60, 41_400, 26.6, 31.1)
      fill.(car, 46, 41_740, 25.1, 30.8, station: "Hillside station")
      fill.(car, 32, 42_105, 26.0, 30.5)
      fill.(car, 25, 42_290, 8.0, 30.3, discount: nil, full: false)
      fill.(car, 18, 42_470, 18.9, 30.3)
      fill.(car, 4, 42_850, 26.4, 30.1, discount: 0.5)
      [ [ 80, 11_360, 3.6, 29.6 ], [ 58, 11_515, 3.5, 29.9 ], [ 37, 11_680, 3.7, 29.4 ], [ 15, 11_838, 3.5, 29.2 ], [ 2, 12_000, 3.6, 29.0 ] ].each do |days_ago, odometer, litres, price|
        fill.(scooter, days_ago, odometer, litres, price, discount: nil)
      end
    end
  end
end
