# The tokens and emblems a deck's cards make, one entry per distinct token. Sets reprint the same token
# over and over, so printings are folded by what the token is (CanonicalPrinting::SAME_TOKEN_KEY) and one
# printing stands for the lot.
#
# -> [{ token: MagicCard, sources: [card name, ...] }, ...] tokens before emblems, then by name
module DeckBuilder
  class LoadTokens < Service
    def initialize(deck:)
      @deck = deck
    end

    def call
      names = @deck.collection_magic_cards.joins(:magic_card).distinct.pluck('magic_cards.name').compact
      return [] if names.empty?

      links = CardToken.where('lower(card_name) IN (?)', names.map(&:downcase)).pluck(:token_id, :card_name)
      return [] if links.empty?

      entries(links).sort_by { |entry| [entry[:token].layout == 'emblem' ? 1 : 0, entry[:token].name.to_s] }
    end

    private

    def entries(links)
      sources = links.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
      printings = MagicCard.where(id: sources.keys)
      canonical = printings.canonical_printings(by: :same_token).pluck(:id).to_set

      printings.includes(:colors).group_by { |token| same_token_key(token) }.values.map do |group|
        { token: pick(group, canonical), sources: group.flat_map { |token| sources[token.id] }.uniq.sort }
      end
    end

    def pick(group, canonical)
      group.find { |token| canonical.include?(token.id) } || group.first
    end

    # the Ruby side of CanonicalPrinting::SAME_TOKEN_KEY
    def same_token_key(token)
      [token.name, token.power, token.toughness, token.text, token.colors.map(&:name).sort.join]
    end
  end
end
