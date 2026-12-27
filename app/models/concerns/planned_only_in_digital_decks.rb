# Keeps owned copies out of digital decks, whichever service is writing the row. See DigitalDeck.
module PlannedOnlyInDigitalDecks
  extend ActiveSupport::Concern

  OWNED_COLUMNS = %w[quantity foil_quantity proxy_quantity proxy_foil_quantity].freeze

  included do
    validate :digital_deck_holds_only_planned_cards
  end

  # planned, and holding no owned copies either - the only kind of row a digital deck may have
  def planned_only?
    planned? && !needed? && OWNED_COLUMNS.all? { |column| self[column].to_i.zero? }
  end

  private

  # planned_only? first: it needs no query, and the collection may not be loaded
  def digital_deck_holds_only_planned_cards
    return if planned_only? || !collection&.digital_deck?

    errors.add(:base, "A digital deck can't hold cards from your collection")
  end
end
