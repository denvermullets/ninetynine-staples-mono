# One Commander Spellbook combo as the game client shows it: which cards make it, what it needs before it
# works, the steps, and what it produces. Takes a stored Combo (a 99staples deck's DeckCombo) or the hash
# CommanderSpellbook::FindCombos returns for one combo (an imported deck or a precon), so both endpoints
# answer with the same shape
class Api::V1::ComboSerializer
  def self.from_record(combo)
    {
      id: combo.spellbook_id,
      cards: combo.combo_cards.sort_by(&:id).map { |card| { name: card.card_name, oracle_id: card.oracle_id } },
      prerequisites: combo.prerequisites.to_s,
      steps: combo.steps.to_s,
      results: combo.results.to_s,
      permalink: combo.permalink
    }
  end

  def self.from_spellbook(combo)
    {
      id: combo[:spellbook_id],
      cards: Array(combo[:cards]).map { |card| { name: card[:name], oracle_id: card[:oracle_id] } },
      prerequisites: combo[:prerequisites].to_s,
      steps: combo[:steps].to_s,
      results: combo[:results].to_s,
      permalink: combo[:permalink]
    }
  end
end
