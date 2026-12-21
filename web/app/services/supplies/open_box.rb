module Supplies
  # Counted in pieces and bought in boxes of one size (a box of 30 tablets, Supplies::CountBy): what
  # is left as sealed boxes and the open one, "3 boxes + 12 tablets in the open box". Nothing is
  # stored about which box is open: it is what the count doesn't fill a whole box with. At a whole
  # number of boxes none is open, unless "Opened a new box" was tapped since (box_opened_at): then one
  # of them is open and full. Once Used empties the open box, the item page asks to open a new one
  # (asks?); "Not yet" (box_later_at) puts that off to one reminder the next morning (Supplies::Alerts).
  # Several brands or sizes have no one open box: there it is nil, and the page shows the count as before.
  class OpenBox
    def self.for(supply, forecast)
      size = supply.box_size
      new(supply, forecast, size) if size && !forecast.brands.several?
    end

    attr_reader :supply, :size, :left, :full, :rest

    def initialize(supply, forecast, size)
      @supply = supply
      @forecast = forecast
      @size = size
      @left = forecast.on_hand_rounded
      @full, @rest = left.divmod(size)
      @full, @rest = @full - 1, size if rest.zero? && left.positive? && opened?
    end

    def word = supply.packed_in
    def inner = supply.unit
    def estimated? = @forecast.estimated? && left.positive?
    def open? = rest.positive?

    # "Opened a new box" since the last count (only means something at a whole number of boxes)
    def opened? = after_count?(supply.box_opened_at)

    # "Used 1 box" is the item's main button, in place of "Used 1 tablet"
    def takes_box? = supply.used_takes_pack

    # Used just emptied the open box and boxes are left: open a new one? Not after "Not yet" or
    # "Opened a new box", and not when the count only got there by a purchase or "I have N left"
    def asks? = !estimated? && left.positive? && !open? && !after_count?(supply.box_later_at) && emptied_by_use?

    # What a "Used 1 box" takes: the open box's rest when one is open and part used, else a whole one
    def box_amount = open? && rest < size ? rest : size

    # A part-used box open: "Used 1 box" asks whether that one was finished or a whole new one was used
    def asks_which_box? = open? && rest < size && full.positive?

    private

    def after_count?(time) = time.present? && time >= supply.level_at

    def emptied_by_use?
      last = supply.counts.reject(&:new_record?).max_by { [ it.counted_at, it.id ] }
      last.present? && last.used_one && last.counted_at >= supply.level_at && (last.level + last.used_count) % size != 0
    end
  end
end
