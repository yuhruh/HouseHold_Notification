# New → Scan product barcode (mode "barcode") and New → Receipt / invoice: a printed receipt's QR codes
# ("receipt") or invoice PDFs ("pdf"). The camera, photo or PDF is read in the browser
# (supply_scan_controller, receipt_pdf_controller); only the barcode number comes here. A barcode the household saved goes straight to that item's
# Bought form (with the product's name filled in); one a product database knows opens New item filled
# in; anything else opens it empty with the barcode attached. New item also offers "It's one of my
# items", for another brand of something already tracked (supplies/purchases#pick). An archived item's
# barcode asks first: Put back and restock (supplies/put_backs), or Add as a new item.
class Supplies::ScansController < ApplicationController
  include HouseholdScoped

  def show
    authorize Supply, :create?
    @mode = params[:mode].presence_in(%w[receipt pdf]) || "barcode"
  end

  def barcode
    authorize Supply, :create?
    code = params[:code].to_s.gsub(/\D/, "")
    unless Supplies::BarcodeLookup.valid?(code)
      return redirect_to scan_household_supplies_path(Current.household), alert: t(".invalid"), status: :see_other
    end

    count_feature("supplies.scan")
    result = Supplies::BarcodeLookup.call(Current.household, code)
    if result.known?
      redirect_to new_household_supply_purchase_path(Current.household, result.supply, scan: 1, barcode: code), notice: t(".known", item: result.supply.name), status: :see_other
    elsif (@archived = archived_with(code))
      # An archived item's barcode: put it back and restock it, or add a new item after all
      @code = code
      @product_name = @archived.barcodes.find { it.code == code }&.product_name
      @new_item = new_item_path(result, code)
      render :archived
    else
      redirect_to new_item_path(result, code), status: :see_other
    end
  end

  private

  def archived_with(code)
    supply = Current.household.supply_barcodes.includes(:supply).find_by(code:)&.supply
    supply if supply&.archived_at
  end

  # New item, filled in from what a product database knows, or empty with the barcode attached
  def new_item_path(result, code)
    if result.found?
      filled = [ "name", ("kind" if result.kind) ].compact
      new_household_supply_path(Current.household, name: result.name, kind: result.kind, barcode: code, source: result.source,
                                original_name: result.original_name, brand: result.brand, product_name: result.name, filled:)
    else
      new_household_supply_path(Current.household, barcode: code, not_found: 1)
    end
  end
end
