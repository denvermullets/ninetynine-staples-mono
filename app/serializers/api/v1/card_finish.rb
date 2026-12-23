# How the game client draws a deck's copies of a printing: 'foil', 'etched', 'surge', or nil for plain cards.
# A deck row only says whether it is foil; which kind comes from the printing.
module Api::V1::CardFinish
  PRELOADS = [:finishes].freeze
  SURGE_PROMO_TYPE = 'surgefoil'.freeze

  # foil: whether the deck has a foil copy. A printing that was never made without foil is foil whatever the
  # deck says, since those are often recorded as regular copies
  def self.for(card, foil:)
    finishes = card.finishes.map(&:name)
    kind_of_foil(card, finishes) if foil || foil_only?(finishes)
  end

  def self.foil_only?(finishes)
    finishes.any? && finishes.exclude?('nonfoil')
  end

  def self.kind_of_foil(card, finishes)
    return 'surge' if card.promo_types.include?(SURGE_PROMO_TYPE)

    finishes.include?('etched') && finishes.exclude?('foil') ? 'etched' : 'foil'
  end
  private_class_method :foil_only?, :kind_of_foil
end
