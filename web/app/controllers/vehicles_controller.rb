# Vehicles (the tab): the household's cars and scooters. Under the title, which vehicle (All, or one),
# then three views: Overview (the month on one line, a card per vehicle, the latest 3 fill-ups), Fill-ups (spend per month
# with the fill-ups below it) and Analysis (Month or Year: totals, km/L per tank, discounts, price per
# litre). With no vehicle yet, the page says what it's for and offers to add one.
class VehiclesController < ApplicationController
  include HouseholdScoped
  before_action :set_vehicle, only: %i[edit update archive]

  VIEWS = %w[overview fill_ups analysis].freeze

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
      fill_ups = year_of(fill_ups)
    end
    # Overview lists only the latest three, in a table
    @fill_ups = @view == "overview" ? fill_ups.limit(3).to_a : fill_ups.to_a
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

  # Fill-ups, a year a page, newest first: each month folded but one. The page opens on the newest year;
  # year=2025 picks another, month=2026-08 (a tapped spend bar) opens that month's year with that month open.
  # Otherwise the newest month on the newest year's page is open (this month, when it has a fill-up), and
  # right after an import every month is, so the imported ones can be checked
  def year_of(fill_ups)
    @years = fill_ups.reorder(nil).distinct.pluck(Arel.sql("EXTRACT(YEAR FROM filled_on)::int")).sort.reverse
    month = (Date.strptime(params[:month].to_s, "%Y-%m") rescue nil)
    @year = [ month&.year, params[:year].to_i ].find { @years.include?(it) } || @years.first
    @open_month = month if month&.year == @year
    @open_all = @imported.present?
    return fill_ups.none unless @year

    year = fill_ups.where(filled_on: Date.new(@year).all_year)
    @open_month ||= year.first&.filled_on&.beginning_of_month if @year == @years.first
    year
  end

  def set_vehicle = @vehicle = Current.household.vehicles.find(params[:id])

  def vehicle_params
    params.expect(vehicle: %i[kind body_style brand model year nickname plate color fuel tank_litres start_odometer])
  end
end
