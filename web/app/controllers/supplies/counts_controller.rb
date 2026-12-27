# −1 Used one (`amount`: Used 3 from "Used 1 ▾", or `other`, the number typed there; 1 when not given)
# and "I have N left". From the list or the item page the row and Forecast card update in place (Turbo
# Stream), with a ✓ line under the buttons after Used, else a toast, that can Undo; Undo deletes that count. With several brands in
# stock, −1 comes with the brand picked (`product`) and the count with a number for each brand
# (`supply_count[brands]`); the item's count is still one number (Supplies::Brands). On the item
# page a brand restocked before it ran out has a −1 per batch (`batch`: the purchase's id).
# A −1 on the wrong brand can be fixed later from History (edit / update: move it, or undo the newest).
class Supplies::CountsController < ApplicationController
  include HouseholdScoped
  before_action :set_supply

  def create
    authorize @supply, :update?
    was = @supply.level
    @count = if params[:used_one].present? then used_one
    elsif params.dig(:supply_count, :brands).present? then counted_by_brand
    else Supplies::RecordCount.call(@supply, count_level, user: Current.user)
    end
    return respond_invalid unless @count.persisted?

    @supply.reload
    @forecast = @supply.forecast
    @toast = params[:used_one].present? ? :used_one : :counted
    # The count before it, for "8 → 7" on its row or card and ✓ line (supply_used_flash): a Used, or a
    # count that changed the number ("3 → 1", or "1 → 5" when more were found)
    @was = was if @toast == :used_one ? was > @supply.level : was != @supply.level
    keep_menu_open(@split || @count) if params[:used_one].present? && (params.key?(:product) || params.key?(:batch))
    respond_to do |format|
      format.turbo_stream { render :update }
      format.html { redirect_to household_supply_path(Current.household, @supply), notice: toast_text, status: :see_other }
    end
  end

  def destroy
    authorize @supply, :update?
    Supplies::RecordCount.undo(@supply.counts.find(params[:id]))
    @supply.reload
    @forecast = @supply.forecast
    @toast = :undone
    keep_menu_open
    respond_to do |format|
      format.turbo_stream { render :update }
      format.html { redirect_to household_supply_path(Current.household, @supply), notice: toast_text, status: :see_other }
    end
  end

  # Undo on the ✓ line a "Which one did you use?" menu shows when it closes: takes back every pick made
  # in it (`ids`, this item's −1s only), newest first. Each must be the newest count when its turn comes
  # (as for any Undo); if something was recorded after them, none is taken back and the toast says why
  def undo_picks
    authorize @supply, :update?
    picks = @supply.counts.where(id: Array(params[:ids]).map(&:to_s), used_one: true).order(id: :desc).to_a
    raise ActiveRecord::RecordNotFound if picks.empty?

    undone = false
    SupplyCount.transaction do
      picks.each do |count|
        raise ActiveRecord::Rollback unless @supply.reload.brands.latest?(count)
        Supplies::RecordCount.undo(count)
      end
      undone = true
    end
    unless undone
      @count = refused(t("supplies.fix.only_one"))
      return respond_invalid
    end

    @supply.reload
    @forecast = @supply.forecast
    @toast = :undone
    keep_menu_open
    respond_to do |format|
      format.turbo_stream { render :update }
      format.html { redirect_to household_supply_path(Current.household, @supply), notice: toast_text, status: :see_other }
    end
  end

  # History › tap a "Used 1" line: which one did you use? The boxes that had some left that day, and
  # "Undo this Used 1" when nothing was bought or counted after it (removing an older one would shift every
  # number after it). A dialog on every screen (the "modal" frame), its own page without JavaScript
  def edit
    authorize @supply, :update?
    set_fix
  end

  # Saves the box picked, or removes the line. From the dialog the item page updates in place (History
  # stays open) with a toast saying what changed; without JavaScript, back to the item page
  def update
    authorize @supply, :update?
    set_fix
    if params[:remove].present?
      return fix_done(t("supplies.fix.not_latest"), error: true) unless @removable

      Supplies::RecordCount.undo(@count)
      return fix_done(:removed)
    end

    choice = @choices.find { it.id == params[:lot].to_s }
    return fix_done(t("supplies.fix.gone"), error: true) unless choice
    return fix_done(t("supplies.fix.unchanged")) if choice.current

    Supplies::RecordCount.move(@count, choice)
    fix_done(t("supplies.fix.moved", name: choice.key.presence || @supply.name, date: l(@count.at.to_date, format: :supply_day), count: @count.used_count))
  end

  helper_method :toast_text

  private

  # Only a −1 can be moved to another box
  def set_fix
    @count = @supply.counts.find(params[:id])
    raise ActiveRecord::RecordNotFound unless @count.used_one?

    brands = @supply.brands
    @choices = brands.choices_for(@count)
    @removable = brands.latest?(@count)
  end

  # `text`, or :removed ("Undone · 5 packs left", once the count is gone)
  def fix_done(text, error: false)
    @supply.reload
    @forecast = @supply.forecast
    @toast = :fixed
    @fix_error = error
    @fix_text = text == :removed ? t("supplies.fix.removed", left: helpers.supply_left(@supply, @forecast)) : text
    respond_to do |format|
      format.turbo_stream { render :update, status: (error ? :unprocessable_content : :ok) }
      format.html do
        redirect_to household_supply_path(Current.household, @supply, history: "open", anchor: helpers.dom_id(@supply, :history)),
                    (error ? :alert : :notice) => @fix_text, status: :see_other
      end
    end
  end

  def set_supply
    @supply = Current.household.supplies.active.includes(:purchases, :counts).find(params[:supply_id])
  end

  # −1 (or −`amount`) of the brand (or the batch) picked. A brand or batch with none left any more
  # (the page was old), or fewer than `amount`, is refused, not taken from another one. `amount` is a
  # whole number from 1 up to the last count ("2.5", "-1", "0" and more than that are refused);
  # Used 1 at 0 stays 0, as before
  def used_one
    amount = params.key?(:amount) || params.key?(:other) ? whole(params[:other].presence || params[:amount]) : 1
    return refused(t("supplies.used_more.whole")) unless amount.is_a?(Integer) && amount.positive?
    return refused(t("supplies.used_more.too_many", left: helpers.supply_count(@supply, @supply.level))) if amount > 1 && amount > @supply.level
    return used_one_of_batch(amount) if params.key?(:batch)
    return Supplies::RecordCount.used_one(@supply, user: Current.user, amount:) unless params.key?(:product)

    @brand = @supply.brands.find(params[:product])
    return refused(t("supplies.brands.gone")) unless @brand
    return used_split(@supply.brands, @brand, amount) if split?(amount)
    return refused(t("supplies.used_more.too_few", left: helpers.supply_count(@supply, @brand.known))) if amount > @brand.known
    Supplies::RecordCount.used_one(@supply, user: Current.user, amount:, product: @brand.key)
  end

  # One batch: a purchase, or the stock with no purchase behind it (Supplies::Brands::NO_PURCHASE)
  def used_one_of_batch(amount)
    brands = @supply.brands
    @batch = brands.find_batch(params[:batch])
    return refused(t("supplies.brands.batch_gone")) unless @batch
    return used_split(brands, @batch, amount) if split?(amount)
    known = brands.known_left(@batch)
    return refused(t("supplies.used_more.too_few", left: helpers.supply_count(@supply, known))) if amount > known
    used_on(@batch, amount)
  end

  # "Used 1 here, Used 1 from Oct 21": with 2 picked in the 1 · 2 · 3 row, a line that shows fewer
  # stays on, and its form sends `here`, what it shows (used-amount). That many come from it, the rest
  # from the other lines (Supplies::Brands#split), one count each, all saved or none. Each is a pick
  # of the menu (@split), so its lines turn green and one Undo takes them all back
  def split?(amount)
    here = whole(params[:here])
    here.is_a?(Integer) && here.positive? && here < amount
  end

  def used_split(brands, line, amount)
    parts = brands.split(line, whole(params[:here]), amount)
    return refused(t("supplies.used_more.too_few", left: helpers.supply_count(@supply, brands.known_of(line)))) unless parts

    counts = []
    SupplyCount.transaction do
      parts.each do |part, how_many|
        counts << used_on(part, how_many)
        raise ActiveRecord::Rollback unless counts.last.persisted?
      end
    end
    return counts.last unless counts.all?(&:persisted?)
    @split = counts
    counts.last
  end

  # A Used on one line of the menu: a batch (with its purchase) or a brand
  def used_on(line, amount)
    return Supplies::RecordCount.used_one(@supply, user: Current.user, amount:, product: line.key) unless line.is_a?(Supplies::Brands::Batch)
    Supplies::RecordCount.used_one(@supply, user: Current.user, amount:, product: line.product, purchase: line.purchase, no_purchase: line.purchase.nil?)
  end

  # A pick in "Which one did you use?" (or the Undo beside the newest one) sends `from`, the menu it was
  # in, and the ids picked since it opened: that menu comes back open, each line it took from green
  # (this item's Used lines only), plus `count`, the one just saved
  def keep_menu_open(count = nil)
    @menu = params[:from].presence_in(%w[row card page])
    return unless @menu
    @picked = @supply.counts.where(id: Array(params[:picked]).map(&:to_s), used_one: true).order(:id).to_a
    @picked.concat(Array(count))
    # The newest pick, for the Undo beside it: every count a split made (`count` several)
    @newest = Array(count).presence
  end

  # An unsaved count carrying `message`, for respond_invalid
  def refused(message) = @supply.counts.new.tap { it.errors.add(:base, message) }

  # "I have N left", one number per brand this item was bought as; the count is their sum
  def counted_by_brand
    known = @supply.brands.keys
    rows = Array(params.dig(:supply_count, :brands)).filter_map { it.permit(:name, :left).to_h if it.respond_to?(:permit) }
    rows = rows.select { known.include?(it[:name].to_s) }
    numbers = rows.to_h { [ it[:name].to_s, whole(it[:left]) ] }
    wrong = numbers.values.find { !it.is_a?(Integer) }
    return Supplies::RecordCount.call(@supply, wrong, user: Current.user) if wrong || numbers.empty?
    Supplies::RecordCount.by_brand(@supply, numbers, user: Current.user)
  end

  # Whole numbers from 0 up only: "2.5" or "-1" is refused, not rounded
  def count_level = whole(params.dig(:supply_count, :level))

  # Digits typed on a Chinese keyboard ("１２") count as 12
  def whole(raw)
    raw = raw.to_s.strip.tr("０-９", "0-9")
    raw.match?(/\A\d+\z/) ? raw.to_i : raw
  end

  def respond_invalid
    message = @count.errors.full_messages.to_sentence
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.update("supply_toast", partial: "supplies/toast", locals: { text: message, count: nil, error: true }), status: :unprocessable_content }
      format.html { redirect_to household_supply_path(Current.household, @supply), alert: message, status: :see_other }
    end
  end

  # Counted in pieces, bought in boxes of one size: "Used 1 tablet · 3 boxes + 11 tablets in the open
  # box", or, when it took the first out of a box nobody had opened, "Used 1 tablet · opened a new
  # box, 29 left in it"
  def box_used_text(box, count)
    amount = helpers.unit_count(@supply.unit, count)
    before = @count.level + count
    opened_before = @supply.box_opened_at && (previous = Supplies::Timeline.new(@supply).events[-2]) && @supply.box_opened_at >= previous.at
    if before % box.size == 0 && count < box.size && box.open? && !opened_before
      t("supplies.open_box.used_opened", amount:, word: helpers.unit_word(box.word), rest: helpers.unit_count(box.inner, box.rest))
    else
      t("supplies.open_box.used", amount:, left: helpers.supply_box_left(box))
    end
  end

  def toast_text
    left = helpers.supply_left(@supply, @forecast)
    case @toast
    when :used_one
      count = (@split || [ @count ]).sum(&:used_count)
      was = ({ was: helpers.number_with_delimiter(@was) } if @was)
      # A split took from two lines: said as a plain Used of the product, not of the line tapped
      product = (@batch&.product || @brand&.key).presence if @split
      if product then t("supplies.toast.used_one_product#{'_was' if was}", product:, left:, count:, **was.to_h)
      elsif @split then t("supplies.toast.used_one#{'_was' if was}", left:, count:, **was.to_h)
      elsif @batch then t("supplies.toast.used_one_batch#{'_was' if was}", batch: helpers.supply_expiry(@batch.expires_on), left:, count:, **was.to_h)
      elsif @brand&.named? then t("supplies.toast.used_one_product#{'_was' if was}", product: @brand.name, left:, count:, **was.to_h)
      elsif (box = Supplies::OpenBox.for(@supply, @forecast)) then box_used_text(box, count)
      elsif @was then t("supplies.toast.used_one_was", was: helpers.number_with_delimiter(@was), left:, count:)
      else t("supplies.toast.used_one", left:, count:)
      end
    when :counted then @was ? t("supplies.toast.counted_was", was: helpers.number_with_delimiter(@was), left:) : t("supplies.toast.counted", left:)
    when :fixed then @fix_text
    else t("supplies.toast.undone", left:)
    end
  end
end
