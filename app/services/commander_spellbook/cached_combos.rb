module CommanderSpellbook
  # The combos a card list contains (Spellbook's "included"), serialized for the API and cached under the card
  # list for a week, so the same deck played again doesn't ask Spellbook twice. Order and case don't matter.
  # Nothing is stored on a deck: this is for card lists 99staples keeps no DeckCombo rows for. Errors aren't
  # cached and come back as { error: }
  class CachedCombos < Service
    CACHE_TTL = 7.days

    def initialize(card_names:, commanders: [])
      @card_names = card_names
      @commanders = commanders
    end

    def call
      cached = Rails.cache.read(cache_key)
      return cached if cached

      found = FindCombos.call(card_names: @card_names, commanders: @commanders)
      return found if found[:error]

      result = { combos: found[:included].map { |combo| Api::V1::ComboSerializer.from_spellbook(combo) },
                 checked_at: Time.current }
      Rails.cache.write(cache_key, result, expires_in: CACHE_TTL)
      result
    end

    private

    def cache_key
      list = [@card_names.map(&:downcase).sort, @commanders.map(&:downcase).sort]
      "commander_spellbook/cached_combos/#{Digest::SHA256.hexdigest(list.to_json)}"
    end
  end
end
