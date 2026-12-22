# Adds every card in a precon to a collection. The result's `wants_filled` lists the owner's want
# list rows the new copies have just filled, so the job can point them at the want list.
class PreconDeckImporter < Service
  include CollectionRecord::PriceCalculator

  BOARD_TYPE_MAP = {
    'mainBoard' => 'mainboard',
    'sideBoard' => 'sideboard',
    'commander' => 'commander'
  }.freeze

  def initialize(precon_deck:, collection:, include_tokens: false)
    @precon_deck = precon_deck
    @collection = collection
    @include_tokens = include_tokens
    @additions = Hash.new { |hash, card| hash[card] = { quantity: 0, foil_quantity: 0 } }
  end

  def call
    cards_count = 0

    ActiveRecord::Base.transaction do
      cards_to_import.includes(:magic_card).find_each do |pdc|
        ChangeLog.track(reason: 'precon') { add_card_to_collection(pdc) }
        cards_count += 1
      end
    end

    { action: :success, deck_name: @precon_deck.name, cards_imported: cards_count,
      wants_filled: WantList::Filled.call(user: @collection.user, additions: @additions) }
  end

  private

  def cards_to_import
    scope = @precon_deck.precon_deck_cards
    scope = scope.where.not(board_type: 'tokens') unless @include_tokens
    scope
  end

  def add_card_to_collection(precon_deck_card)
    @magic_card = precon_deck_card.magic_card
    @board_type = map_board_type(precon_deck_card.board_type)
    collection_card = find_or_initialize_collection_card
    normal_change, foil_change = quantity_changes(precon_deck_card)

    update_collection_card(collection_card, normal_change, foil_change)
    update_collection_totals(normal_change, foil_change)
    record_addition(normal_change, foil_change)
  end

  # a card can sit on more than one board, so its copies are summed before the want list is asked
  def record_addition(normal_change, foil_change)
    @additions[@magic_card][:quantity] += normal_change
    @additions[@magic_card][:foil_quantity] += foil_change
  end

  def find_or_initialize_collection_card
    CollectionMagicCard.find_or_initialize_by(
      collection: @collection,
      magic_card: @magic_card,
      card_uuid: @magic_card.card_uuid,
      board_type: @board_type
    )
  end

  def map_board_type(precon_board_type)
    BOARD_TYPE_MAP.fetch(precon_board_type, 'mainboard')
  end

  def quantity_changes(precon_deck_card)
    if precon_deck_card.is_foil
      [0, precon_deck_card.quantity]
    else
      [precon_deck_card.quantity, 0]
    end
  end

  def update_collection_card(collection_card, normal_change, foil_change)
    collection_card.update!(
      quantity: collection_card.quantity + normal_change,
      foil_quantity: collection_card.foil_quantity + foil_change
    )
  end

  def update_collection_totals(normal_change, foil_change)
    CollectionRecord::UpdateTotals.call(
      collection: @collection,
      changes: {
        quantity: normal_change,
        foil_quantity: foil_change,
        proxy_quantity: 0,
        proxy_foil_quantity: 0,
        real_price: calculate_price_change(normal_change, foil_change),
        proxy_price: 0
      }
    )
  end
end
