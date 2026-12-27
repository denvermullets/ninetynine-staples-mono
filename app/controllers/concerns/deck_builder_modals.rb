module DeckBuilderModals
  extend ActiveSupport::Concern

  def confirm_remove_modal
    card = @deck.collection_magic_cards.find(params[:card_id])
    render partial: 'deck_builder/confirm_modal', locals: {
      title: 'Remove Card', message: "Remove #{card.magic_card.name} from deck?", confirm_text: 'Remove',
      confirm_url: remove_card_deck_builder_path(@deck, card_id: card.id), confirm_method: :delete, danger: true
    }
  end

  def confirm_finalize_modal
    # same count as the Staged figure in the deck stats: staged copies that have a source to move from
    staged = @deck.collection_magic_cards.staged.from_collection.sum(CollectionMagicCard::STAGED_QUANTITY_SQL)
    render partial: 'deck_builder/confirm_modal', locals: {
      title: 'Finalize Deck',
      message: helpers.finalize_confirm_message(staged),
      confirm_text: 'Finalize', confirm_url: finalize_deck_builder_path(@deck),
      confirm_method: :post, danger: false
    }
  end

  def edit_deck_modal
    @available_tags = Tag.alphabetical
    render partial: 'deck_builder/edit_deck_modal',
           locals: { deck: @deck, available_tags: @available_tags, form_params: decks_index_params }
  end

  def transfer_card_modal
    card = @deck.collection_magic_cards.find(params[:card_id])
    collections = current_user.collections.physical.where.not(id: @deck.id).order(:name)
    render partial: 'deck_builder/transfer_card_modal', locals: {
      card: card, deck: @deck, collections:
    }
  end

  def swap_printing_modal
    card = @deck.collection_magic_cards.find(params[:card_id])
    printings = printings_for(card.magic_card.scryfall_oracle_id)
    render partial: 'deck_builder/swap_printing_modal', locals: { card: card, deck: @deck, printings: printings }
  end

  def swap_source_modal
    card = @deck.collection_magic_cards.staged.find(params[:card_id])
    available_sources = DeckBuilder::FindAvailableSources.call(card: card, user: current_user, deck: @deck)
    render partial: 'deck_builder/swap_source_modal', locals: {
      card: card,
      deck: @deck,
      available_sources: available_sources
    }
  end

  def choose_printing_modal
    magic_card = MagicCard.find(params[:magic_card_id])
    printings = printings_for(magic_card.scryfall_oracle_id)
    render partial: 'deck_builder/choose_printing_modal',
           locals: { magic_card: magic_card, deck: @deck, printings: printings }
  end

  def edit_quantity_modal
    card = @deck.collection_magic_cards.find(params[:card_id])
    # blank unless the card is staged from a collection, the only case with a source to run out of
    available = DeckBuilder::CalculateEditAvailability.call(card: card)
    render partial: 'deck_builder/edit_quantity_modal',
           locals: { card: card, deck: @deck, available_quantities: available }
  end

  def find_replacements_modal
    card = @deck.collection_magic_cards.find(params[:card_id])
    result = CardAnalysis::ReplacementFinder.call(
      magic_card: card.magic_card, deck: @deck, user: current_user
    )
    pagy_obj, paginated = pagy(:offset, result[:candidates], limit: 21)
    render partial: 'deck_builder/find_replacements_modal',
           locals: { card: card, deck: @deck, roles: result[:roles], candidates: paginated, pagy: pagy_obj }
  end

  def tags_modal
    card = @deck.collection_magic_cards.find(params[:card_id])
    render partial: 'deck_builder/tags_modal', locals: { magic_card: card.magic_card }
  end

  def export_modal
    export_text = DeckBuilder::ExportDeck.call(deck: @deck)
    render partial: 'deck_builder/export_modal', locals: { deck: @deck, export_text: export_text }
  end

  private

  def printings_for(oracle_id)
    MagicCard.where(scryfall_oracle_id: oracle_id, card_side: [nil, 'a'])
             .includes(:boxset).order('boxsets.release_date DESC')
  end
end
