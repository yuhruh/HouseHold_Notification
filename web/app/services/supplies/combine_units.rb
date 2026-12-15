module Supplies
  # Combine (Supplies::Combine) when the two items count differently: one in packs of 4 and the other
  # in boxes of 40, or one already counted in pieces (Supplies::CountBy). Added up as they are, a box
  # would join as one pack, so Combine asks first, with what each has in pieces:
  # - :pieces turns both into pieces (a product with no size yet is given one: `sizes`), then combines;
  # - :packs keeps the item kept counted in packs, boxes and bags: a source counted in pieces is turned
  #   back first. Not offered when the item kept is counted in pieces.
  # Its products keep what they come in either way (Combine#keep_words).
  class CombineUnits
    # One item in the question: what it has in each word ("pack" => 17), and in pieces (nil while a
    # product has no size)
    Side = Data.define(:supply, :by_word, :pieces)

    def initialize(source, target)
      @source, @target = source, target
    end

    # Asked when both are bought in packs, boxes or bags and they don't count alike: another word, one
    # counted in pieces and the other not, or, both counted in packs, sizes that differ
    def ask?
      return false unless @source.bought_in_packs? && @target.bought_in_packs?
      return true if @source.pack_word != @target.pack_word || @source.packed_in.present? != @target.packed_in.present?
      @target.in_packs? && (sizes(@source) + sizes(@target)).uniq.size > 1
    end

    def source = @source_side ||= side(@source)
    def target = @target_side ||= side(@target)

    # Pieces need every product's size, all holding the same thing (pieces, not rolls and pieces), and
    # a purchase or old price to keep a size that is given here
    def pieces? = inners.size <= 1 && missing.all? { |supply, keys| keys.all? { holds_size?(supply, it) } }

    def keep? = @target.in_packs?

    # The products with no size yet, per item: { supply => ["Ciao 560g"] }
    def missing = @missing ||= [ @source, @target ].to_h { [ it, it.in_packs? ? CountBy.new(it).missing_sizes : [] ] }.reject { |_, keys| keys.empty? }

    # What both are called inside: "piece"
    def inner = inners.first || "piece"

    # Both in pieces, or nil while a size is missing
    def pieces = ([ source.pieces, target.pieces ].sum if source.pieces && target.pieces)

    # Kept in packs: what the item kept will have in each word, its own word first
    def kept_words = source.by_word.merge(target.by_word) { |_, a, b| a + b }

    # `to`: :pieces or :packs; `sizes`: { supply id => { product key => size } } for the missing ones
    def call(to:, sizes: {}, user:)
      raise ArgumentError, "can't combine in #{to}" unless to == :pieces ? pieces? : (to == :packs && keep?)

      Supply.transaction do
        if to == :pieces
          give_sizes(sizes)
          [ @source, @target ].each { |supply| CountBy.call(supply.reload, to: :pieces) if supply.in_packs? }
        elsif @source.packed_in
          CountBy.call(@source, to: :packs)
        end
        Combine.call(@source.reload, into: @target.reload, user:)
      end
    end

    private

    def sizes(supply) = supply.pack_sizes.values.map(&:first)

    def inners = @inners ||= (@source.pack_sizes.values + @target.pack_sizes.values).map(&:last).uniq

    def holds_size?(supply, key) = (supply.purchases.to_a + supply.prices.to_a).any? { Brands.key(it.product_name) == key }

    def side(supply)
      known = Brands.new(supply).known_at.select { |_, left| left.positive? }
      sizes = supply.pack_sizes
      if supply.packed_in
        by_word = known.group_by { |key, _| supply.pack_word_for(key) }.transform_values { |all| all.sum { |key, left| sizes[key] ? (left.to_f / sizes[key].first).ceil : left } }
        Side.new(supply:, by_word:, pieces: known.values.sum)
      else
        by_word = known.group_by { |key, _| supply.pack_word_for(key) }.transform_values { it.sum(&:last) }
        pieces = known.sum { |key, left| left * sizes[key].first } if known.keys.all? { sizes.key?(it) }
        Side.new(supply:, by_word:, pieces:)
      end
    end

    # Each missing size goes on its product's newest purchase (else old price), which CountBy reads
    def give_sizes(given)
      missing.each do |supply, keys|
        keys.each do |key|
          size = given.dig(supply.id.to_s, key).to_s
          raise ArgumentError, "no size for #{key}" unless size.match?(/\A\d+\z/) && size.to_i.between?(2, 999)
          entry = (supply.purchases.to_a + supply.prices.to_a).select { Brands.key(it.product_name) == key }.max_by { [ it.purchased_on, it.created_at ] }
          entry.update_columns(pack_size: size.to_i, pack_unit: inner)
        end
      end
    end
  end
end
