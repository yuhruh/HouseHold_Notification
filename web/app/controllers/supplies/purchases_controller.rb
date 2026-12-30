# Bought more: a restock of one supply (and, with the box ticked, a paid Ledger expense). "Log a
# purchase…" first asks what was bought (#pick): the items to buy soon first, then the rest.
#
# One item can be several brands. A scanned barcode no item has yet comes here from New item's "It's
# one of my items": #pick asks which item, and saving the purchase remembers the barcode for it
# (SupplyBarcode.remember), with the product's name, which the next scan fills in.
class Supplies::PurchasesController < ApplicationController
  include HouseholdScoped
  before_action :set_supply, only: %i[new create]
  before_action :set_scan

  def pick
    authorize Supply, :create?
    today = Current.household.today
    supplies = Current.household.supplies.active.includes(:purchases, :counts).order(:name).map { [ it, it.forecast(today:) ] }
    @buy_soon, @others = supplies.partition { it.last.needs_buying? }
    @archived = Current.household.supplies.where.not(archived_at: nil).order(:name).to_a
  end

  def new
    authorize @supply, :update?
    product = @product_name || (@supply.barcodes.find { it.code == @barcode }&.product_name if @barcode)
    scanned = product.present?
    # Otherwise the product bought last, picked among "What did you buy?" (none named: none picked)
    product ||= @supply.latest_purchase&.product_name.presence
    # Filled in from the last time: of this product when a scan says which, so another brand's price
    # isn't offered as this one's (a brand bought for the first time starts with no price)
    last = @supply.latest_purchase
    same = @supply.purchases.select { it.product_name == product }.max_by { [ it.purchased_on, it.created_at ] } if product
    from = same || last
    @purchase = @supply.purchases.new(purchased_on: Current.household.today, quantity: from&.quantity, total_price: (product ? same : last)&.total_price,
                                      store: from&.store, currency: Current.household.default_currency, left_before: @supply.forecast.on_hand_rounded,
                                      product_name: product)
    # Counted in packs: the size this brand came in last time (Supply#pack_sizes)
    @pack_prefilled = @purchase.fill_pack_size
    # Counted in pieces: the number is packs, as bought
    @purchase.quantity = [ @purchase.quantity / @purchase.pack_size, 1 ].max if @supply.packed_in && @purchase.quantity && @purchase.pack_size
    @scanned_name = scanned
    # Some still left with an expiry date: named under Expires, so this one's date gets entered too
    @use_first = @supply.forecast.brands.batches.first
    @use_first = nil unless @use_first&.expires_on
    from_plan
  end

  def create
    authorize @supply, :update?
    attributes = pieces(purchase_params)
    if attributes == :no_size
      # Counted in pieces, a product with no size can't be turned into pieces: ask for it
      @purchase = @supply.purchases.new(purchase_params)
      @purchase.errors.add(:base, :needed_in_pieces, pack: helpers.unit_word(@purchase.pack_word), pieces: helpers.unit_word(@supply.unit, :other))
    else
      SupplyPurchase.transaction do
        @purchase = Supplies::LogPurchase.call(@supply, attributes, user: Current.user, add_to_ledger: params[:add_to_ledger] == "1")
        SupplyBarcode.remember(@supply, @barcode, product_name: @purchase.product_name) if @barcode && @purchase.persisted?
      end
    end
    if @purchase.persisted?
      notice = t(@purchase.record ? ".saved_with_ledger" : ".saved", count: @purchase.quantity, unit: helpers.unit_count(@supply.unit, @purchase.quantity), item: @supply.name)
      flash[:notice_more] = helpers.supply_use_first_note(@supply.reload, @purchase)
      redirect_to household_supply_path(Current.household, @supply), notice:, status: :see_other
    else
      @purchase.quantity = params.dig(:supply_purchase, :quantity) if @supply.packed_in
      render :new, status: :unprocessable_content
    end
  end

  private

  # Bought them? Restock 12 › from Plan a purchase (supplies/plans): how many and the expiry date
  # filled in from the plan, and its answer under Expires ("From your plan: …")
  def from_plan
    return unless params[:plan] == "1"
    inputs = Supplies::PlanPurchase.inputs(params)
    return unless Supplies::PlanPurchase.whole(params[:quantity]) && inputs[:expires_on]
    @purchase.quantity = inputs[:quantity]
    @purchase.expires_on = inputs[:expires_on]
    plan = Supplies::PlanPurchase.new(@supply, forecast: @supply.forecast, **inputs.except(:anyway))
    @plan = plan if plan.state.in?(%i[fits left none])
  end

  def set_supply
    @supply = Current.household.supplies.active.includes(:purchases, :counts, :prices, :barcodes).find(params[:supply_id])
  end

  # From a scan: the barcode, the product's name a lookup found, and whether the barcode is still
  # free to be remembered for the item picked (@link)
  def set_scan
    code = params[:barcode].to_s.gsub(/\D/, "")
    @barcode = code if Supplies::BarcodeLookup.valid?(code)
    @product_name = params[:product_name].to_s.squish.presence
    @link = @barcode.present? && SupplyBarcode.free?(Current.household, @barcode)
  end

  def purchase_params
    params.expect(supply_purchase: %i[quantity total_price store purchased_on expires_on left_before product_name pack_size pack_unit pack_name] + Supplies::PaidAmount::KEYS)
  end

  # Counted in pieces (Supplies::CountBy), Restock asks how many packs: saved as the pieces in them.
  # With no pack size given, the size this product came in before; with none at all, :no_size
  def pieces(attributes)
    return attributes unless @supply.packed_in && params[:in_packs] == "1"
    size = attributes[:pack_size].presence&.to_i || @supply.pack_size_for(attributes[:product_name])&.first
    return :no_size unless size
    packs = attributes[:quantity].to_s
    return attributes unless size.positive? && packs.match?(/\A\d+\z/)
    attributes.merge(quantity: packs.to_i * size, pack_size: size, pack_name: attributes[:pack_name].presence || @supply.pack_name_for(attributes[:product_name]))
  end
end
