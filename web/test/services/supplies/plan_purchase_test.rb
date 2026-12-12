require "test_helper"

class Supplies::PlanPurchaseTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    travel_to Time.zone.local(2026, 12, 13, 10)
    # 2 bottles left, about 1 a day: they run out ~Dec 15
    @supply = @home.supplies.create!(name: "Soy milk", kind: "toiletries", unit: "bottle", level: 2, guess_days_per_unit: 1)
  end

  teardown { travel_back }

  def plan(quantity, expires_on, supply: @supply, **options)
    Supplies::PlanPurchase.new(supply.reload, forecast: supply.forecast, quantity:, expires_on:, **options)
  end

  def dec(day) = Date.new(2026, 12, day)

  test "12 that expire Dec 25: the 2 you have go first, ~2 of the new ones would be left" do
    p = plan(12, dec(25))
    assert_equal dec(15), p.start_on
    assert_equal 10, p.days_until_expiry
    assert_equal 10, p.used
    assert_equal 2, p.left
    assert_equal :left, p.state
    assert_equal 10, p.instead, "Buy 10 instead"
    assert_equal dec(26), p.last_on
    assert_not p.ready?, "nothing decided yet: no Restock"

    bar = p.segments
    assert_equal [ 14.3, 71.4, 14.3, 0 ], [ bar.have, bar.used, bar.over, bar.pending ]
    assert_equal 85.7, bar.line
  end

  test "Buy 12 anyway keeps 12 and offers Restock; it does nothing when they'd all be used" do
    kept = plan(12, dec(25), anyway: true)
    assert kept.kept?
    assert kept.ready?
    assert_equal 2, kept.left

    fits = plan(6, dec(23), anyway: true)
    assert_not fits.kept?
    assert fits.ready?
  end

  test "6 that expire Dec 23: all used, the last one Dec 20, 3 days to spare" do
    p = plan(6, dec(23))
    assert_equal :fits, p.state
    assert_equal 6, p.used
    assert_equal dec(20), p.last_on
    assert_equal 3, p.spare_days
    assert_nil p.instead
    assert p.ready?
    assert_equal 10, plan(10, dec(25)).used, "10 fit exactly, with a day to spare"
    assert_equal 1, plan(10, dec(25)).spare_days
  end

  test "a date before the first new one would be opened: none used, check again a week before" do
    p = plan(6, dec(14))
    assert_equal :none, p.state
    assert_equal 0, p.used
    assert_equal 0, p.days_until_expiry
    assert_equal dec(13), p.check_again_on, "never before today"

    @supply.update!(level: 20, level_at: Time.current)
    far = plan(6, dec(30))
    assert_equal dec(13) + 20, far.start_on
    assert_equal :none, far.state
    assert_equal dec(13) + 13, far.check_again_on
  end

  test "a date that has passed, and no date yet" do
    past = plan(6, dec(12))
    assert_equal :past, past.state
    assert_not past.ready?

    waiting = plan(12, nil)
    assert_equal :waiting, waiting.state
    bar = waiting.segments
    assert_nil bar.line
    assert_equal [ 14.3, 0, 0, 85.7 ], [ bar.have, bar.used, bar.over, bar.pending ]
  end

  test "no usage rate yet: it asks, and a typed guess stands in for this check only" do
    new_item = @home.supplies.create!(name: "Oat milk", kind: "toiletries", unit: "bottle", level: 2)
    assert_equal :ask, plan(6, dec(25), supply: new_item).state
    assert_nil plan(6, dec(25), supply: new_item).segments

    guessed = plan(6, dec(25), supply: new_item, days_per_unit: 2)
    assert guessed.guessed?
    assert_equal dec(17), guessed.start_on, "2 left at one every 2 days"
    assert_equal 4, guessed.used
    assert_equal 2, guessed.left
    assert_nil new_item.reload.guess_days_per_unit, "nothing saved"
  end

  test "nothing left: the new ones start today" do
    @supply.update!(level: 0, level_at: Time.current)
    p = plan(5, dec(20))
    assert_equal dec(13), p.start_on
    assert_equal :fits, p.state
    assert_equal 0, p.segments.have
  end

  test "stock that expires before it's used up is gone on its date, so the new ones start then" do
    @supply.update!(level: 0, level_at: Time.current)
    Supplies::LogPurchase.call(@supply, { quantity: 6, total_price: 200, purchased_on: Date.current, left_before: 0, expires_on: dec(15) }, user: nil)
    p = plan(3, dec(20))
    assert_equal dec(15), p.start_on, "6 would last to Dec 19, but they expire Dec 15"
    assert_equal :fits, p.state
  end

  test "a rate that's a hair off a whole number doesn't lose or add a bottle" do
    @supply.update!(level: 0, level_at: Time.current)
    [ 6.9999999 / 7, 7.0000001 / 7 ].each do |rate|
      forecast = @supply.forecast
      forecast.define_singleton_method(:rate) { rate }
      p = Supplies::PlanPurchase.new(@supply, forecast:, quantity: 12, expires_on: dec(23))
      assert_equal 10, p.used, rate
      assert_equal dec(24), p.last_on, rate
    end
  end

  test "inputs from a query string: whole numbers, real dates, Buy 10 instead wins over the field" do
    inputs = ->(params, **options) { Supplies::PlanPurchase.inputs(ActionController::Parameters.new(params), **options) }
    assert_equal({ quantity: 12, expires_on: dec(25), days_per_unit: nil, anyway: false }, inputs.({ quantity: "12", expires_on: "2026-12-25" }))
    assert_equal 10, inputs.({ quantity: "12", set_quantity: "10" })[:quantity]
    assert_not inputs.({ quantity: "12", set_quantity: "10", anyway: "1" })[:anyway], "Buy 10 instead isn't Buy anyway"
    assert inputs.({ quantity: "12", anyway: "1" })[:anyway]
    assert_equal 6, inputs.({}, quantity: 6)[:quantity], "the last pack when nothing was typed"
    assert_equal 1, inputs.({ quantity: "abc" })[:quantity]
    assert_equal 1, inputs.({ quantity: "0" })[:quantity]
    assert_equal 1, inputs.({ quantity: "100000" })[:quantity]
    assert_nil inputs.({ expires_on: "2026-02-31" })[:expires_on]
    assert_nil inputs.({ expires_on: "soon" })[:expires_on]
    assert_nil inputs.({ days: "-3" })[:days_per_unit]
  end
end
