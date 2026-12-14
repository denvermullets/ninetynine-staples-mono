# Records which cards make which tokens, from one mtgjson set file. mtgjson says it both ways and
# neither is complete: a token's relatedCards.reverseRelated names cards from any set (so an old printing
# with no tokens of its own still finds them), and a card's relatedCards.tokens lists token uuids the
# token side sometimes leaves out.
#
# Links are only ever added. A token uuid from a set not ingested yet is skipped and picked up when the
# card's set is ingested again.
module CardIngestion
  class TokenLinker < Service
    SLICE = 1000

    # a set file's `data`, paper printings only, like the rest of ingestion
    def self.from_set(data)
      paper = ->(card) { Array(card['availability']).include?('paper') }
      call(cards: Array(data['cards']).select(&paper), tokens: Array(data['tokens']).select(&paper))
    end

    def initialize(cards:, tokens:)
      @cards = Array(cards)
      @tokens = Array(tokens)
    end

    # -> number of links written (new or already there)
    def call
      pairs = (reverse_pairs + forward_pairs).uniq
      return 0 if pairs.empty?

      token_ids = MagicCard.where(card_uuid: pairs.map(&:first).uniq, is_token: true).pluck(:card_uuid, :id).to_h
      now = Time.current
      rows = pairs.filter_map do |uuid, name|
        token_id = token_ids[uuid]
        { token_id:, card_name: name, created_at: now, updated_at: now } if token_id
      end

      rows.each_slice(SLICE) { |slice| CardToken.insert_all(slice, unique_by: %i[token_id card_name]) }
      rows.size
    end

    private

    # [[token uuid, card name], ...]
    def reverse_pairs
      @tokens.flat_map do |token|
        names = token.dig('relatedCards', 'reverseRelated') || token['reverseRelated']
        Array(names).filter_map { |name| [token['uuid'], name] if name.present? && token['uuid'].present? }
      end
    end

    def forward_pairs
      @cards.flat_map do |card|
        Array(card.dig('relatedCards', 'tokens')).filter_map { |uuid| [uuid, card['name']] if card['name'].present? }
      end
    end
  end
end
