# The combos a 99staples deck contains. A deck the deck builder has checked answers with its stored
# DeckCombo rows as they are, however old: refreshing them is the deck owner's call, on 99staples. A deck
# never checked is looked up like an imported deck (CommanderSpellbook::CachedCombos) and nothing is stored
# on it
class Api::V1::DeckCombosController < Api::V1::BaseController
  def show
    deck = visible_decks.find(params[:deck_id])
    return render json: { combos: stored_combos(deck), checked_at: deck.combos_checked_at } if deck.combos_checked_at

    result = CommanderSpellbook::CachedCombos.call(card_names: card_names(deck), commanders: commander_names(deck))
    return render_error(:bad_gateway, 'combos_unavailable', result[:error]) if result[:error]

    render json: { combos: result[:combos], checked_at: result[:checked_at] }
  end

  private

  def visible_decks
    Collection.decks.where(user_id: current_api_user.id).or(Collection.decks.viewable_by_link)
  end

  def stored_combos(deck)
    Combo.joins(:deck_combos)
         .merge(DeckCombo.included_combos.where(collection_id: deck.id))
         .includes(:combo_cards).order(:spellbook_id)
         .map { |combo| Api::V1::ComboSerializer.from_record(combo) }
  end

  # the same lists SyncDeckCombos sends
  def card_names(deck)
    deck.collection_magic_cards.includes(:magic_card).map { |row| row.magic_card.name }.uniq
  end

  def commander_names(deck)
    deck.commanders.map { |row| row.magic_card.name }
  end
end
