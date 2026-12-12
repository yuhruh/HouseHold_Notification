module Supplies
  # Plan a purchase (the item page's "Will we use it up before it expires?"): if you bought
  # `quantity` more that expire on `expires_on`, would they all be used by then?
  #
  # What you have now is used first, so the new ones start the day it runs out (Stock Forecast's
  # "Runs out", which already drops older stock on its own expiry date), or today when nothing is
  # left. From then they go at the usage rate: used by the expiry date = rate × the days in between,
  # rounded down. The rest would still be there when they expire.
  #
  # The rate is the forecast's. With none yet, `days_per_unit` (a guess typed in the card, "one lasts
  # about N days") stands in for this check only. Nothing here is saved.
  #
  # state:
  # - :ask      no rate and no guess: the card asks how long one lasts
  # - :waiting  no date yet
  # - :past     the date has passed
  # - :fits     all used before the date
  # - :left     some would be left (`left`); `instead` is the most that would be used up
  # - :none     none would be opened before the date
  # `anyway` (Buy 12 anyway) keeps a :left or :none plan as it is: `kept?`, and Restock is offered.
  class PlanPurchase
    MAX = 9_999
    CHECK_AGAIN_DAYS = 7
    # Float rates (7 a week is 1.0000001 a day) shouldn't turn 10.0 into 9 or 6 into 7
    SLACK = 1e-6

    # Widths in % of the bar, today on the left: what you have, the new ones used before the date,
    # the new ones still there after it, and (no date yet) the new ones with no date to compare.
    # `line` is where the expiry date falls, nil without one
    Segments = Data.define(:have, :used, :over, :pending, :line)

    attr_reader :supply, :forecast, :quantity, :expires_on, :days_per_unit, :today

    # The plan's inputs from a query string, cleaned: a whole number 1–9999 (Buy 10 instead's
    # set_quantity wins over the field; `quantity` when neither is given), a real date, the typed
    # "one lasts about N days", and Buy 12 anyway (only on its own click, not with set_quantity)
    def self.inputs(params, quantity: nil)
      { quantity: whole(params[:set_quantity]) || whole(params[:quantity]) || quantity || 1,
        expires_on: date(params[:expires_on]), days_per_unit: whole(params[:days]),
        anyway: params[:anyway] == "1" && params[:set_quantity].blank? }
    end

    def self.whole(value)
      number = Integer(value.to_s.strip, 10, exception: false)
      number if number&.between?(1, MAX)
    end

    def self.date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end

    def initialize(supply, forecast:, quantity:, expires_on:, days_per_unit: nil, anyway: false)
      @supply, @forecast = supply, forecast
      @today = forecast.today
      @quantity = quantity.to_i.clamp(1, MAX)
      @expires_on = expires_on
      @days_per_unit = days_per_unit&.to_i&.clamp(1, MAX)
      @anyway = anyway
    end

    # Units used per day: the forecast's, else the typed guess
    def rate
      return @rate if defined?(@rate)
      @rate = if forecast.enough_data? then forecast.rate
      elsif days_per_unit then 1.0 / days_per_unit
      end
    end

    # The rate is the typed guess, not one the app has learned
    def guessed? = rate.present? && !forecast.enough_data?

    def state
      @state ||= if rate.nil? then :ask
      elsif expires_on.nil? then :waiting
      elsif expires_on < today then :past
      elsif left.zero? then :fits
      elsif used.zero? then :none
      else :left
      end
    end

    def kept? = @anyway && %i[left none].include?(state)

    # Bought them? Restock N: once the answer is in and nothing is left to decide
    def ready? = state == :fits || kept?

    # Left now, as the forecast estimates it
    def on_hand = forecast.on_hand

    def on_hand_rounded = forecast.on_hand_rounded

    # The day the first new one is opened
    def start_on
      return unless rate
      @start_on ||= begin
        date = forecast.enough_data? ? forecast.run_out_on : today + (on_hand / rate + SLACK).floor
        [ date || today, today ].max
      end
    end

    # Days from the first new one to the expiry date (0 when it expires before then)
    def days_until_expiry = expires_on && start_on ? [ (expires_on - start_on).to_i, 0 ].max : nil

    def used
      return 0 unless rate && expires_on
      (rate * days_until_expiry + SLACK).floor.clamp(0, quantity)
    end

    def left = quantity - used

    # Buy N instead: the most that would be used up in time
    def instead = state == :left ? used : nil

    # The day the last new one is used
    def last_on = start_on && start_on + [ (quantity / rate - SLACK).ceil, 1 ].max - 1

    def spare_days = expires_on && last_on ? (expires_on - last_on).to_i : nil

    # None in time: when it's worth checking again
    def check_again_on = start_on && [ start_on - CHECK_AGAIN_DAYS, today ].max

    def segments
      return unless start_on
      ends = last_on + 1
      stop = [ expires_on || ends, ends ].max
      total = [ (stop - today).to_f, 1.0 ].max
      pct = ->(days) { (days.to_f / total * 100).round(1) }
      have = (start_on - today).to_i
      new_days = (ends - start_on).to_i
      if expires_on.nil? || state == :past
        Segments.new(have: pct.(have), used: 0, over: 0, pending: pct.(new_days), line: nil)
      else
        used_days = [ ([ expires_on, ends ].min - start_on).to_i, 0 ].max
        Segments.new(have: pct.(have), used: pct.(used_days), over: pct.(new_days - used_days), pending: 0, line: pct.((expires_on - today).to_i))
      end
    end
  end
end
