# Turning a digital deck into one built from real cards: it becomes a commander deck with every card still
# planned, then its owner goes through the cards they have and picks where each comes from. Picking only
# stages a card. Nothing leaves a collection until the deck is finalized.
module DeckBuilderSourcing
  extend ActiveSupport::Concern

  def confirm_convert_modal
    render partial: 'deck_builder/confirm_modal', locals: {
      title: 'Convert to Commander Deck', message: helpers.convert_confirm_message, confirm_text: 'Convert',
      confirm_url: convert_to_commander_deck_builder_path(@deck), confirm_method: :post, danger: false
    }
  end

  def convert_to_commander
    @deck.update!(collection_type: 'commander_deck') if @deck.digital_deck?
    redirect_to deck_builder_path(@deck), status: :see_other
  end

  def source_next_modal
    render(**next_source_modal(after: params[:after]))
  end

  private

  # what the modal shows after a card has been picked or skipped: the next one, or that there are no more
  def next_source_modal(after:)
    card = DeckBuilder::NextToSource.call(deck: @deck, user: current_user, after: after)
    return { partial: 'deck_builder/sourcing_done_modal', locals: { deck: @deck } } unless card

    sources = DeckBuilder::FindAvailableSources.call(card: card, user: current_user, deck: @deck)
    { partial: 'deck_builder/swap_source_modal',
      locals: { card: card, deck: @deck, available_sources: sources, one_by_one: true } }
  end
end
