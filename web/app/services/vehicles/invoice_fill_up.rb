module Vehicles
  # A gas station's e-invoice (its two QR codes, read in the browser by supply_scan_controller) turned
  # into a fill-up to check: the fuel line gives the fuel (95無鉛 → 95), litres and price per litre;
  # the invoice gives the date and what was paid. A discount line has a negative price, which the
  # reader leaves out, so the discount is what the fuel lines add up to less the total. The station
  # is the name the household gave this seller's tax ID, if any. The odometer is always typed.
  class InvoiceFillUp
    Result = Data.define(:attributes, :scanned, :error, :existing, :seller_tax_id) do
      def ok? = error.nil?
    end

    def self.call(household, left, right) = new(household).call(left, right)

    # "95無鉛汽油" → "95", "超級柴油" → "diesel"; nil for anything that isn't fuel
    def self.fuel_of(text)
      text = text.to_s
      return "diesel" if text.include?("柴油") || text.match?(/diesel/i)
      return unless text.match?(/油|無鉛|unleaded|gasoline|petrol/i)
      text[/(?<!\d)(92|95|98)(?!\d)/, 1]
    end

    def initialize(household) = @household = household

    def call(left, right)
      receipt = Supplies::EInvoiceParser.call(left, right)
      existing = @household.fill_ups.find_by(invoice_no: receipt.invoice_no)
      return result(error: :duplicate, existing:) if existing

      base = { filled_on: receipt.issued_on, invoice_no: receipt.invoice_no }
      station = @household.receipt_sellers.find_by(tax_id: receipt.seller_tax_id)&.name if receipt.seller_tax_id
      base[:station] = station if station
      scanned = [ :filled_on, (:station if station) ].compact
      fuel_items = receipt.items.select { self.class.fuel_of(it.text) }
      return result(attributes: base.merge(paid: receipt.total, paid_edited: true), scanned:, error: :no_fuel, seller_tax_id: receipt.seller_tax_id) if fuel_items.empty?

      item = fuel_items.max_by(&:amount)
      litres = fuel_items.sum(&:quantity)
      pump = fuel_items.sum(&:amount)
      attributes = base.merge(fuel: self.class.fuel_of(item.text), litres:, unit_price: item.unit_price)
      discount = (pump - receipt.total).round
      attributes.merge!(discount_mode: "total", discount_value: discount) if discount.positive?
      fill_up = FillUp.new(household: @household, currency: @household.default_currency, **attributes.slice(:litres, :unit_price, :discount_mode, :discount_value))
      fill_up.send(:work_out_paid)
      # The invoice's own total wins when rounding makes the worked-out one a dollar off
      attributes.merge!(paid: receipt.total, paid_edited: true) if fill_up.paid != receipt.total
      scanned += %i[fuel litres unit_price]
      scanned << :discount_value if discount.positive?
      result(attributes:, scanned:, seller_tax_id: receipt.seller_tax_id)
    rescue Supplies::EInvoiceParser::Invalid
      result(error: :invalid)
    end

    private

    def result(attributes: {}, scanned: [], error: nil, existing: nil, seller_tax_id: nil) = Result.new(attributes:, scanned:, error:, existing:, seller_tax_id:)
  end
end
