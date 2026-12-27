# A digital deck is a list to brew and playtest with, not cards on hand. Its rows are always planned
# (staged, with no source collection), so everything that counts owned copies or their value already
# passes over them: collection totals, value history, exports, trades.
module DigitalDeck
  extend ActiveSupport::Concern

  DIGITAL_TYPE = 'digital_deck'.freeze

  included do
    # the collections that can hold real cards
    scope :physical, -> { where('collections.collection_type IS DISTINCT FROM ?', DIGITAL_TYPE) }
    # what a commander deck filter returns: digital decks are mixed in, with or without a commander yet
    scope :commander_decks, -> { where(collection_type: ['commander_deck', DIGITAL_TYPE]) }
    # the ones judged as commander decks (brackets, rules): a digital deck has no format of its own, so it
    # needs a commander first
    scope :commander_format, lambda {
      where(collection_type: 'commander_deck').or(
        where(collection_type: DIGITAL_TYPE, id: CollectionMagicCard.commanders.select(:collection_id))
      )
    }

    validate :only_holds_planned_cards, if: -> { persisted? && collection_type_changed? && digital_deck? }
  end

  def digital_deck?
    collection_type == DIGITAL_TYPE
  end

  # the model's side of the commander_decks scope
  def listed_as_commander_deck?
    commander_deck? || digital_deck?
  end

  def commander_format?
    commander_deck? || (digital_deck? && collection_magic_cards.commanders.exists?)
  end

  # What a page shows for the deck. The total_* columns only count owned copies, so they stay 0 here.
  def listed_card_count
    return total_cards unless digital_deck?

    collection_magic_cards.sum(Arel.sql(CollectionMagicCard::DECKLIST_QUANTITY_SQL))
  end

  def listed_value
    return total_value unless digital_deck?

    collection_magic_cards.includes(:magic_card).sum(&:staged_real_value)
  end

  private

  def only_holds_planned_cards
    return if collection_magic_cards.all?(&:planned_only?)

    errors.add(:base, "A deck with cards you own, need or have staged from a collection can't become a digital deck")
  end
end
