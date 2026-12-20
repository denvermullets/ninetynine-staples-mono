# The detected bracket of a card list 99staples doesn't store as a deck: one imported into the client, or a
# precon. Stored decks carry theirs in the deck summary
class Api::V1::BracketsController < Api::V1::BaseController
  MAX_CARDS = Api::V1::CombosController::MAX_CARDS

  def create
    params.require(:cards)
    cards = entries(:cards)
    commanders = entries(:commanders)
    if cards.size + commanders.size > MAX_CARDS
      return render_error(:unprocessable_content, 'too_many_ids', "At most #{MAX_CARDS} cards per request")
    end

    result = DeckRules::EstimateBracket.call(cards: cards, commanders: commanders)
    render json: { detected_bracket_level: result[:detected_bracket]&.level, combos_checked: result[:combos_checked] }
  end

  private

  # anything that isn't an object with a name is left out
  def entries(key)
    Array.wrap(params[key]).grep(ActionController::Parameters).filter_map do |raw|
      name = raw[:name].to_s.strip
      next if name.blank?

      { name: name, oracle_id: raw[:oracle_id].to_s, quantity: [raw.fetch(:quantity, 1).to_i, 1].max }
    end
  end
end
