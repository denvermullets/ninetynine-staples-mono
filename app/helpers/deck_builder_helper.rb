module DeckBuilderHelper
  def finalize_confirm_message(staged_count)
    moves = case staged_count
            when 0 then 'There are no staged cards to move.'
            when 1 then 'This moves 1 staged card out of its source collection and into this deck.'
            else "This moves #{staged_count} staged cards out of their source collections and into this deck."
            end
    "#{moves} Planned cards aren't affected — they stay planned until you own them. Continue?"
  end
end
