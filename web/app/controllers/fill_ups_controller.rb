# Log a fill-up: typed in, or from the gas station's e-invoice (scan: the browser reads its two QR codes
# with supply_scan_controller and posts them to scanned, which opens the form filled in, the scanned
# fields tagged). The odometer is always typed. The form works out what was paid, km/L for this tank and
# the price against the last one live (fuel_form_controller), from the numbers form_context passes it.
class FillUpsController < ApplicationController
  include HouseholdScoped
  include InlinePaymentMethod
  before_action :set_fill_up, only: %i[edit update destroy]

  def new
    authorize FillUp
    vehicle = vehicles.find { it.id.to_s == params[:vehicle_id] } || vehicles.first
    return redirect_to(new_household_vehicle_path(Current.household)) unless vehicle
    @fill_up = new_fill_up(vehicle)
    apply_station_discount
    form_context
  end

  def create
    authorize FillUp
    @fill_up = Current.household.fill_ups.new(fill_up_params)
    @fill_up.vehicle = vehicles.find { it.id == @fill_up.vehicle_id }
    @fill_up.created_by = Current.user
    @fill_up.filled_by = Current.user
    if save_with_payment_method
      remember_station
      # "Make 98 Focus's usual fuel", ticked under Fuel
      @fill_up.vehicle.update(fuel: @fill_up.fuel) if params[:make_usual_fuel] == "1" && @fill_up.vehicle
      redirect_to after_save_path, notice: inline_payment_method_notice(t(".saved"), @new_payment_method)
    else
      @scanned = Array(params[:scanned]).map(&:to_sym)
      form_context
      render :new, status: :unprocessable_content
    end
  end

  def edit
    authorize @fill_up
    form_context
  end

  def update
    authorize @fill_up
    @fill_up.assign_attributes(fill_up_params)
    if save_with_payment_method
      redirect_to after_save_path, notice: inline_payment_method_notice(t(".saved"), @new_payment_method)
    else
      form_context
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    authorize @fill_up
    @fill_up.destroy!
    redirect_to household_vehicles_path(Current.household, view: "fill_ups"), notice: t(".deleted"), status: :see_other
  end

  # The camera page; vehicle_id rides along so the form opens on that vehicle
  def scan
    authorize FillUp
  end

  def scanned
    authorize FillUp, :scan?
    vehicle = vehicles.find { it.id.to_s == params[:vehicle_id] } || vehicles.first
    return redirect_to(new_household_vehicle_path(Current.household)) unless vehicle
    result = Vehicles::InvoiceFillUp.call(Current.household, params[:left], params[:right])
    count_feature("vehicles.scan")
    case result.error
    when :invalid
      return redirect_to scan_household_fill_ups_path(Current.household, vehicle_id: vehicle.id), alert: t("fill_ups.scan.invalid"), status: :see_other
    when :duplicate
      return redirect_to household_vehicles_path(Current.household, view: "fill_ups"), alert: t("fill_ups.scan.duplicate", date: l(result.existing.filled_on, format: :vehicle_day)), status: :see_other
    end
    # Fuel the vehicle doesn't take? Then the invoice is probably for the other vehicle
    fuel = result.attributes[:fuel]
    vehicle = vehicles.find { it.fuel == fuel } || vehicle if fuel && vehicle.fuel != fuel && !params[:vehicle_id].present?
    @fill_up = new_fill_up(vehicle)
    @fill_up.assign_attributes(result.attributes)
    @fill_up.price_source = "scanned" if result.scanned.include?(:unit_price)
    apply_station_discount unless result.scanned.include?(:unit_price)
    @scanned = result.scanned
    @seller_tax_id = result.seller_tax_id
    flash.now[:alert] = t("fill_ups.scan.no_fuel") if result.error == :no_fuel
    form_context
    render :new
  end

  # 中油's stations for the station sheet, compact: [code, name, city+district, lat, lng, self-service 1/0].
  # The browser searches and sorts them by distance itself, so where you are never leaves the phone
  def stations
    authorize FillUp, :new?
    count_feature("vehicles.stations")
    return unless stale?(etag: [ CpcStation.maximum(:updated_at), CpcStation.count ], public: false)
    expires_in 1.day
    render json: CpcStation.compact_list
  end

  private

  def set_fill_up = @fill_up = Current.household.fill_ups.find(params[:id])

  def vehicles = @vehicles ||= Vehicle.name_all(Current.household.vehicles.active.ordered.to_a)

  # Today, you as who filled up, the vehicle's usual fuel, and from its last fill-up: the station and
  # payment method (if it's yours). Paid is left for you to type
  def new_fill_up(vehicle)
    last = Current.household.fill_ups.where(vehicle:).order(filled_on: :desc, odometer: :desc).first
    Current.household.fill_ups.new(vehicle:, filled_on: Current.household.today, fuel: vehicle.fuel, filled_by: Current.user, full_tank: true,
                                   discount_mode: "per_litre", payment_method_id: (last.payment_method_id if last&.payment_method&.mine?(Current.user)), station: last&.station,
                                   brand: last&.brand, cpc_station_code: last&.cpc_station_code, paid_edited: true)
  end

  def household_stations = @household_stations ||= Vehicles::FillUpStations.new(Current.household, except: (@fill_up if @fill_up&.persisted?))

  # Last time's discount at this station (a 中油 self-service station not used before: 自助加油, to
  # check), and the price per litre: 中油's list price, or the one typed there last for a brand with no
  # price feed. The form tags each with where it came from
  def apply_station_discount
    entry = household_stations.info[FillUp.station_key(@fill_up.station)]
    if entry&.dig(:discount)
      @fill_up.assign_attributes(discount_mode: entry[:discount][:mode], discount_value: entry[:discount][:value], discount_kind: entry[:discount][:kind])
      @discount_from = "last"
    elsif entry.nil? && @fill_up.brand == "cpc" && CpcStation.exists?(code: @fill_up.cpc_station_code, self_service: true)
      @fill_up.assign_attributes(discount_mode: "per_litre", discount_value: FillUp::SELF_SERVICE_OFF[@fill_up.fuel], discount_kind: t("fill_ups.form.self_service_kind"))
      @discount_from = "self_service"
    end
    apply_station_price(entry)
  end

  # No price stored for the day yet: 中油 is asked now (FuelPrice.ensure_for); if it can't be reached,
  # the form says so and opens the price line
  def apply_station_price(entry)
    @price_unavailable = FuelPrice.ensure_for(@fill_up.filled_on || Current.household.today) == :failed
    typed = entry&.dig(:prices, @fill_up.fuel) if @fill_up.brand != "cpc"
    if typed
      @fill_up.assign_attributes(unit_price: typed, price_source: "typed")
      @price_from = "last"
    elsif (list = FuelPrice.for(@fill_up.fuel, @fill_up.filled_on))
      @fill_up.assign_attributes(unit_price: list, price_source: "list")
      @price_from = @fill_up.brand == "cpc" ? "list" : "check"
    end
  end

  # Saves the fill-up with a payment method typed in under "+ New payment method…", both or neither
  def save_with_payment_method
    @new_payment_method = inline_payment_method(:fill_up)
    return false if inline_payment_method_invalid?(@new_payment_method, @fill_up)
    FillUp.transaction do
      if @new_payment_method
        @new_payment_method.save! if @new_payment_method.new_record?
        @fill_up.payment_method = @new_payment_method
      end
      @fill_up.save!
    end
    true
  rescue ActiveRecord::RecordInvalid
    false
  end

  def fill_up_params
    permitted = params.expect(fill_up: %i[vehicle_id filled_on odometer fuel litres unit_price discount_mode discount_value discount_kind
                                          paid paid_edited full_tank missed_before station brand cpc_station_code price_source payment_method_id invoice_no])
    if permitted.key?(:paid_edited)
      permitted[:paid_edited] = ActiveModel::Type::Boolean.new.cast(permitted[:paid_edited]) && permitted[:paid].present?
      permitted.delete(:paid) unless permitted[:paid_edited]
    end
    # Only this household's vehicles (an archived one keeps its own), members and payment methods
    if permitted.key?(:vehicle_id) && vehicles.none? { it.id.to_s == permitted[:vehicle_id].to_s } && permitted[:vehicle_id].to_s != @fill_up&.vehicle_id.to_s
      permitted[:vehicle_id] = nil
    end
    own_payment_method(permitted, @fill_up&.payment_method_id_was)
  end

  # A station typed for a scanned invoice is remembered for that seller, so the next scan fills it in
  def remember_station
    tax_id = params[:seller_tax_id].to_s
    return unless tax_id.match?(/\A\d{8}\z/) && @fill_up.station.present?
    seller = Current.household.receipt_sellers.find_or_initialize_by(tax_id:)
    seller.update(name: @fill_up.station, skip: true) if seller.new_record?
  end

  def after_save_path = household_vehicles_path(Current.household, view: "fill_ups", vehicle: (@fill_up.vehicle_id if vehicles.size > 1))

  # What the form's live maths needs, per vehicle: the last reading, the last full tank's reading and
  # the litres put in since (top-ups), and the tank size; per fuel, the last paid and pump price per litre.
  # Editing, only what came before this fill-up counts
  def form_context
    @vehicles_for_form = vehicles
    @vehicles_for_form |= [ @fill_up.vehicle ] if @fill_up.vehicle
    before = Current.household.fill_ups.where.not(id: @fill_up.id).to_a
    before.select! { it.odometer < @fill_up.odometer } if @fill_up.persisted?
    @vehicle_data = @vehicles_for_form.to_h do |vehicle|
      list = before.select { it.vehicle_id == vehicle.id }.sort_by { [ it.odometer, it.filled_on, it.id ] }
      full = list.select(&:full_tank).last
      since = full ? list.select { it.odometer > full.odometer } : []
      [ vehicle.id, { last: list.last&.odometer || (vehicle.start_odometer if vehicle.start_odometer.positive?), full: full&.odometer,
                      since: since.sum(&:litres).to_f, since_paid: since.sum(&:paid).to_f, tank: vehicle.tank_litres&.to_f, fuel: vehicle.fuel, name: vehicle.display_name } ]
    end
    when_ = @fill_up.persisted? ? [ @fill_up.filled_on, @fill_up.odometer ] : nil
    @last_prices = Vehicle::FUELS.filter_map do |fuel|
      list = before.select { it.fuel == fuel && it.litres.positive? }
      list.select! { ([ it.filled_on, it.odometer ] <=> when_) == -1 } if when_
      last = list.max_by { [ it.filled_on, it.created_at || Time.current, it.id ] }
      [ fuel, { paid: last.paid_per_litre.to_f.round(2), pump: last.unit_price.to_f, discount: last.discount_per_litre.to_f.round(2) } ] if last
    end.to_h
    @fuel_prices = FuelPrice.on(@fill_up.filled_on || Current.household.today)
    @station_info = household_stations.info
    @station_buttons = household_stations.buttons(@fill_up.station)
    @past_discounts = household_stations.past_discounts
  end
end
