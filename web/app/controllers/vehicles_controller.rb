# Vehicles (the tab): the household's cars and scooters. Under the title, which vehicle (All, or one),
# then three views: Overview (the month on one line, a card per vehicle, the latest 3 fill-ups), Fill-ups (spend per month
# with the fill-ups below it) and Analysis (Month or Year: totals, km/L per tank, discounts, price per
# litre). With no vehicle yet, the page says what it's for and offers to add one.
class VehiclesController < ApplicationController
  include HouseholdScoped
  before_action :set_vehicle, only: %i[edit update archive]

  VIEWS = %w[overview fill_ups analysis].freeze
  FILL_UPS_PER = [ 20, 10, 50, 100 ].freeze # 20 to start
  FILL_UPS_MAX_PER = 500

  def index
    authorize Vehicle
    @vehicles = Vehicle.name_all(Current.household.vehicles.active.ordered.to_a)
    @archived = Current.household.vehicles.where.not(archived_at: nil).ordered.to_a
    @view = params[:view].presence_in(VIEWS) || "overview"
    @chosen = @vehicles.find { it.id.to_s == params[:vehicle] } || @archived.find { it.id.to_s == params[:vehicle] }
    Vehicle.name_all(@archived)
    shown = @chosen ? [ @chosen ] : @vehicles + @archived
    @summary = Vehicles::Summary.new(Current.household, vehicles: shown, period: params[:period])
    return if @view == "analysis"
    fill_ups = Current.household.fill_ups.where(vehicle: shown).includes(:filled_by).order(filled_on: :desc, odometer: :desc, id: :desc)
    if @view == "fill_ups"
      @imported = Current.household.fill_up_imports.imported.where(undone_at: nil).find_by(id: params[:imported]) if params[:imported].present?
      fill_ups = fill_ups.where(fill_up_import: @imported, full_tank: false) if @imported && params[:top_ups] == "1"
      fill_ups = page_of(fill_ups)
    end
    @fill_ups = fill_ups.to_a
    # A month's heading adds up all of it, also on Fill-ups, where a month can carry on from one page to
    # the next. Overview lists only the latest three, in a table
    @month_totals = month_totals(@all_fill_ups, @fill_ups) if @view == "fill_ups"
    @month_totals ||= @fill_ups.group_by { it.filled_on.beginning_of_month }.transform_values { it.sum(&:paid) }
    @fill_ups = @fill_ups.first(3) if @view == "overview"
    @prices = Vehicles::PriceChange.new(Current.household.fill_ups.to_a)
  end

  def new
    authorize Vehicle
    @vehicle = Current.household.vehicles.new(kind: params[:kind].presence_in(Vehicle::KINDS.values) || "car")
    @vehicle.fuel = @vehicle.car? ? "95" : "92"
  end

  def create
    authorize Vehicle
    @vehicle = Current.household.vehicles.new(vehicle_params)
    @vehicle.position = Current.household.vehicles.maximum(:position).to_i + 1
    if @vehicle.save
      redirect_to household_vehicles_path(Current.household), notice: t(".created", name: @vehicle.display_name)
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    authorize @vehicle
  end

  def update
    authorize @vehicle
    if @vehicle.update(vehicle_params)
      redirect_to household_vehicles_path(Current.household, vehicle: @vehicle.id), notice: t(".saved", name: Vehicle.find(@vehicle.id).display_name)
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Sold: it leaves the lists (its fill-ups stay in the months they were made). Again brings it back
  def archive
    authorize @vehicle
    name = @vehicle.display_name
    if @vehicle.archived?
      # Back in the lists it may share a name with another vehicle: then it asks for a nickname
      unless @vehicle.update(archived_at: nil)
        return redirect_to edit_household_vehicle_path(Current.household, @vehicle), alert: @vehicle.errors.full_messages.to_sentence
      end
      redirect_to household_vehicles_path(Current.household, vehicle: @vehicle.id), notice: t(".unarchived", name: Vehicle.find(@vehicle.id).display_name)
    else
      @vehicle.update!(archived_at: Time.current)
      redirect_to household_vehicles_path(Current.household), notice: t(".archived", name:)
    end
  end

  private

  # Fill-ups, a page at a time: 20 to start, or 10 / 50 / 100 / a number up to 500 (remembered on this
  # device). month=2026-08 (a tapped spend bar) opens the page that month starts on
  def page_of(fill_ups)
    @all_fill_ups = fill_ups
    @per = fill_ups_per
    @total = fill_ups.count
    @pages = [ (@total + @per - 1) / @per, 1 ].max
    month = (Date.strptime(params[:month].to_s, "%Y-%m") rescue nil)
    page = month && params[:page].blank? ? fill_ups.where(filled_on: month.next_month..).count / @per + 1 : params[:page].to_i
    @page = page.clamp(1, @pages)
    fill_ups.limit(@per).offset((@page - 1) * @per)
  end

  def fill_ups_per
    per = (params[:per] == "custom" ? params[:per_custom] : params[:per]).to_i
    return cookies.permanent[:fill_ups_per] = per if per.between?(1, FILL_UPS_MAX_PER)

    saved = cookies[:fill_ups_per].to_i
    saved.between?(1, FILL_UPS_MAX_PER) ? saved : FILL_UPS_PER.first
  end

  # The whole of each month on the page; the first one says "(continued)" when the page before ended in it
  def month_totals(all, shown)
    return {} if shown.empty?

    first = shown.first.filled_on.beginning_of_month
    @continued = first if @page > 1 && all.offset((@page - 1) * @per - 1).first&.filled_on&.beginning_of_month == first
    all.reorder(nil).where(filled_on: shown.last.filled_on.beginning_of_month..shown.first.filled_on.end_of_month)
       .pluck(:filled_on, :paid).group_by { it.first.beginning_of_month }.transform_values { |rows| rows.sum { it.last.to_d } }
  end

  def set_vehicle = @vehicle = Current.household.vehicles.find(params[:id])

  def vehicle_params
    params.expect(vehicle: %i[kind brand model year nickname plate fuel tank_litres start_odometer])
  end
end
