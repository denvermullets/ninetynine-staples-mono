module DeckBuilder
  class LoadCards < Service
    # viewer: whoever is looking, whose private tags the my_tags grouping uses
    def initialize(deck:, grouping:, sort_by:, viewer: nil)
      @deck = deck
      @grouping = grouping
      @sort_by = sort_by
      @viewer = viewer
    end

    def call
      all_cards = @deck.collection_magic_cards
                       .includes(magic_card: [:boxset, :sub_types, :colors, { magic_card_color_idents: :color },
                                              :game_changer])

      staged = all_cards.staged
      mark_source_issues(staged)
      mark_owned_elsewhere(staged.select(&:planned?))
      needed = all_cards.needed
      owned = all_cards.finalized.owned
      cards_to_group = staged + needed + owned

      {
        staged_cards: staged,
        needed_cards: needed,
        owned_cards: owned,
        grouped_cards: GroupCards.call(cards: cards_to_group, grouping: @grouping, sort_by: @sort_by,
                                       card_tags: card_tags(cards_to_group)),
        stats: build_stats(cards_to_group, staged, needed, owned),
        bracket_result: detect_bracket,
        violations_result: DeckRules::Evaluate.call(deck: @deck)
      }
    end

    private

    # worked out here on every load anyway, so the decks index gets to reuse it
    def detect_bracket
      result = DeckRules::DetectBracket.call(deck: @deck)
      level = result[:detected_bracket]&.level
      Collection.where(id: @deck.id).save_detected_bracket(level) if @deck.commander_format?
      result
    end

    def card_tags(cards)
      mode = GroupCards::TAG_GROUPINGS[@grouping]
      return {} unless mode

      CardTagGroups.call(oracle_ids: cards.map { |card| card.magic_card.scryfall_oracle_id }, mode: mode,
                         user: @viewer)
    end

    def mark_source_issues(staged)
      issues = SourceShortfall.call(deck: @deck)
      staged.each { |card| card.source_issue = issues[card.id] }
    end

    # Only for the deck's owner: it says what is in their collections, private ones too. A digital deck shows
    # no staging, so it has its own page for this.
    def mark_owned_elsewhere(planned)
      return if planned.empty? || @deck.digital_deck? || @viewer != @deck.user

      owned = MagicCard.where(id: planned.map(&:magic_card_id))
                       .where(scryfall_oracle_id: OwnedElsewhere.call(deck: @deck, user: @viewer)).ids.to_set
      planned.each { |card| card.owned_elsewhere = owned.include?(card.magic_card_id) }
    end

    def build_stats(cards, staged, needed, owned)
      planned, staged_owned = staged.partition(&:planned?)

      {
        total: cards.sum(&:display_quantity),
        staged: staged_owned.sum(&:total_staged),
        **planned_stats(planned),
        needed: needed.sum(&:display_quantity),
        owned: owned.sum(&:display_quantity),
        value: calculate_deck_value(cards),
        real_value: calculate_real_value(cards),
        proxy_value: calculate_proxy_value(cards)
      }
    end

    # every card in a digital deck is planned, so there the count would only repeat the total
    def planned_stats(planned)
      planned = [] if @deck.digital_deck?

      { planned: planned.sum(&:total_staged),
        owned_elsewhere: planned.select(&:owned_elsewhere).sum(&:total_staged) }
    end

    def calculate_deck_value(cards)
      cards.sum(&:display_value)
    end

    def calculate_real_value(cards)
      cards.sum { |card| card.staged? ? card.staged_real_value : card.real_value }
    end

    def calculate_proxy_value(cards)
      cards.sum { |card| card.staged? ? card.staged_proxy_value : card.proxy_value }
    end
  end
end
