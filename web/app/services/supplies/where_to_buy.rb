module Supplies
  # The item page's Where to buy: every purchase and old price with a price, compared at the price
  # Supply#cheaper_first uses (per piece when every one says what's in its pack, else per unit).
  #
  # - `brands`: one per brand (the product named, "" for none), cheapest first, each with its best
  #   price at every store it was bought at, the store that sold it cheapest first;
  # - `stores`: one per store, cheapest first, each with its best price for every brand bought there,
  #   and how much was spent there.
  class WhereToBuy
    # One brand at one store: its cheapest purchase or old price there, and how many there were
    Offer = Data.define(:brand, :store, :best, :times)
    Brand = Data.define(:key, :offers) do
      def best = offers.first.best
      def store = offers.first.store
      def times = offers.sum(&:times)
    end
    Store = Data.define(:name, :offers, :last_on, :spent) do
      def best = offers.first.best
      def times = offers.sum(&:times)
    end

    NO_STORE = "—".freeze

    def initialize(supply)
      @supply = supply
      @priced = supply.priced
      @per_piece = supply.compares_by_piece?
      @price = @per_piece ? :piece_price.to_proc : :unit_price.to_proc
    end

    def any? = @priced.any?

    def several_brands? = brands.size > 1

    def several_stores? = stores.size > 1

    # The price everything is compared at, for one purchase or old price
    def price_of(entry) = @price.(entry)

    # Compared per piece (every one says what's in its pack) rather than per unit
    def per_piece? = @per_piece

    def cheapest = brands.first&.best

    # How much more than the cheapest of all it costs a unit (or a piece), or nil when it costs the same
    def more_than_cheapest(entry)
      more = price_of(entry) - price_of(cheapest)
      more if more.round(1).positive?
    end

    def brands
      @brands ||= offers.group_by(&:brand).map { |key, mine| Brand.new(key:, offers: by_price(mine)) }.sort_by { price_of(it.best) }
    end

    def stores
      @stores ||= offers.group_by(&:store).map do |name, mine|
        bought = @priced.select { store_of(it) == name }
        purchases = bought.select { it.is_a?(SupplyPurchase) }
        Store.new(name:, offers: by_price(mine), last_on: bought.map(&:purchased_on).max, spent: purchases.sum(&:total_price))
      end.sort_by { price_of(it.best) }
    end

    # The brand's offer at another store that is cheaper than this one, if any
    def cheaper_elsewhere(offer)
      best = brands.find { it.key == offer.brand }.offers.first
      best if best.store != offer.store && price_of(best.best) < price_of(offer.best)
    end

    private

    def offers
      @offers ||= @priced.group_by { [ Brands.key(it.product_name), store_of(it) ] }.map do |(brand, store), mine|
        Offer.new(brand:, store:, best: mine.min_by { [ price_of(it), -it.purchased_on.jd ] }, times: mine.size)
      end
    end

    def store_of(entry) = entry.store.presence || NO_STORE

    def by_price(offers) = offers.sort_by { price_of(it.best) }
  end
end
