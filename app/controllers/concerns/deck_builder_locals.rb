# What the partials on a deck's page are rendered with when an action streams them back.
module DeckBuilderLocals
  extend ActiveSupport::Concern

  private

  def deck_cards_locals
    {
      grouped_cards: @grouped_cards, view_mode: @view_mode,
      is_owner: @is_owner, deck: @deck,
      combo_card_oracle_ids: @combo_card_oracle_ids, sort_by: @sort_by
    }
  end

  def combo_actions_locals
    {
      deck: @deck, is_owner: @is_owner,
      combos_checked_at: @combos_checked_at,
      combo_card_oracle_ids: @combo_card_oracle_ids,
      deck_cards_changed: @deck_cards_changed
    }
  end

  def bracket_locals
    { bracket_result: @bracket_result, deck: @deck, is_owner: @is_owner,
      combo_count: @combo_count || 0 }
  end

  def violations_locals
    { violations_result: @violations_result }
  end
end
