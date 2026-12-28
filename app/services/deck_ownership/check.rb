# What it would take to build a digital deck on paper: the cards its owner has free, the ones their other
# decks have, and the ones still to get.
#
# The tabs overlap. A card with a copy in a binder and another in a deck is on both, each listing only its
# own copies, so either tab is the whole answer to its question. `only_in_decks` is the part of the decks
# tab that has no free copy to use instead: it, the available and the missing add up to the deck, less its
# basic lands. Everyone has those, so they are only counted, never looked up. Snow basics are looked up.
module DeckOwnership
  class Check < Service
    TABS = %i[available in_decks missing].freeze
    BASICS = DeckRules::Evaluators::Base::BASIC_LAND_NAMES
    NOWHERE = { free: [], in_decks: [] }.freeze

    def initialize(deck:, user:)
      @deck = deck
      @user = user
    end

    def call
      counts = tabs.transform_values { |cards| cards.sum(&:quantity) }

      { tabs: tabs, counts: counts, basics: basics, missing_value: tabs[:missing].sum(&:value),
        only_in_decks: cards.sum { |card| card[:quantity] } - counts[:available] - counts[:missing] }
    end

    private

    def tabs
      @tabs ||= { available: rows { |card| [card[:free_count], card[:free]] },
                  in_decks: rows { |card| [card[:deck_count], card[:in_decks]] },
                  missing: rows { |card| [card[:quantity] - card[:free_count] - card[:deck_count], []] } }
    end

    # a tab's rows, given how many copies of a card it has and where. More than the deck needs don't count
    def rows
      cards.filter_map do |card|
        copies, locations = yield(card)
        next unless copies.positive?

        needed = card[:quantity]
        Row.new(**card.slice(:magic_card, :board_type, :unit_price),
                needed: needed, quantity: [copies, needed].min, locations: locations)
      end
    end

    # { name => copies }
    def basics
      deck_cards.select { |card| basic?(card) }.to_h { |card| [card[:magic_card].name, card[:quantity]] }
    end

    def basic?(card) = BASICS.include?(card[:magic_card].name)

    def cards
      @cards ||= begin
        checked = deck_cards.reject { |card| basic?(card) }
        locations = Locate.call(user: @user, oracle_ids: checked.pluck(:key))

        checked.map do |card|
          found = locations.fetch(card[:key], NOWHERE)
          card.merge(found, free_count: found[:free].sum(&:quantity), deck_count: found[:in_decks].sum(&:quantity))
        end
      end
    end

    # the sideboard has to be built too, unlike in a comparison
    def deck_cards
      @deck_cards ||= DeckComparison::LoadSide::FromDeck.call(viewer: @user, deck_id: @deck.id, sideboard: true)
                                                        .fetch(:cards, [])
    end
  end
end
