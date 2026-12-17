# Combos for a card list 99staples doesn't store combos for: a deck imported into the client, or a precon.
# Asks Commander Spellbook through CommanderSpellbook::CachedCombos, so a card list already asked about this
# week is answered from the cache
class Api::V1::CombosController < Api::V1::BaseController
  MAX_CARDS = 250

  def create
    cards = names(:cards)
    commanders = names(:commanders, required: false)
    if cards.size + commanders.size > MAX_CARDS
      return render_error(:unprocessable_content, 'too_many_ids', "At most #{MAX_CARDS} cards per request")
    end

    result = CommanderSpellbook::CachedCombos.call(card_names: cards, commanders: commanders)
    return render_error(:bad_gateway, 'combos_unavailable', result[:error]) if result[:error]

    render json: { combos: result[:combos], checked_at: result[:checked_at] }
  end

  private

  def names(key, required: true)
    list = required ? params.require(key) : params.fetch(key, [])
    Array.wrap(list).map { |name| name.to_s.strip }.compact_blank.uniq
  end
end
