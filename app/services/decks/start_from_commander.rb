module Decks
  # "Brew this" on the brew page: a new commander deck named after the card, with the card already
  # in the command zone. The commander goes in as a planned card - no source collection - so starting
  # a brew never pulls a copy out of the user's binders; they pick a source in the deck builder.
  class StartFromCommander < Service
    DESCRIPTION = 'from Brew This'.freeze

    class Failed < StandardError; end

    def initialize(user:, magic_card:)
      @user = user
      @magic_card = magic_card
    end

    def call
      return { success: false, error: "#{@magic_card.name} cannot be a commander" } unless @magic_card.can_be_commander

      deck = ActiveRecord::Base.transaction { create_deck }

      { success: true, deck: deck }
    rescue ActiveRecord::RecordInvalid, Failed => e
      { success: false, error: e.message }
    end

    private

    def create_deck
      deck = @user.collections.create!(
        name: @magic_card.name, description: DESCRIPTION, collection_type: 'commander_deck'
      )

      added = DeckBuilder::AddCard.call(deck: deck, magic_card_id: @magic_card.id)
      # AddCard reports failure rather than raising, so raise here or the empty deck would be kept
      raise Failed, added[:error] unless added[:success]

      added[:card].update!(board_type: 'commander')
      deck
    end
  end
end
