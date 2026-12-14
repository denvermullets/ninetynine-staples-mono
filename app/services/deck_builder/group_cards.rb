module DeckBuilder
  class GroupCards < Service
    # A tag grouping puts a card under every tag it has, so its groups overlap; LoadCards looks the tags up.
    TAG_GROUPINGS = { 'tags_broad' => 'broad', 'tags_specific' => 'specific', 'my_tags' => 'mine' }.freeze
    GROUPING_OPTIONS = (%w[type mana_value color color_identity rarity set real_vs_proxy none] +
                        TAG_GROUPINGS.keys).freeze
    UNTAGGED = 'Untagged'.freeze
    # broad tags are categories, so a card outside all of them is uncategorized rather than untagged
    UNCATEGORIZED = 'Other'.freeze
    # Sorters take the group's cards too, so tag groups can lead with the biggest (the catch-all last).
    TAG_GROUP_SORTER = ->(k, cards) { [[UNTAGGED, UNCATEGORIZED].include?(k) ? 1 : 0, -cards.size, k.downcase] }
    DEFAULT_GROUP_SORTER = ->(k, _) { k.to_s }
    SORT_OPTIONS = %w[name mana_value price rarity edhrec salt].freeze

    TYPE_ORDER = %w[
      Creature Planeswalker Instant Sorcery Artifact Enchantment Land Battle Other
    ].freeze

    RARITY_ORDER = %w[mythic rare uncommon common].freeze

    GROUP_SORTERS = {
      'type' => ->(k, _) { [TYPE_ORDER.index(k) || 999, k] },
      'mana_value' => ->(k, _) { k == 'X' ? 999 : k.to_i },
      'real_vs_proxy' => ->(k, _) { k == 'Real' ? 0 : 1 },
      **TAG_GROUPINGS.keys.index_with { TAG_GROUP_SORTER }
    }.freeze

    # card_tags: { scryfall_oracle_id => [tag label, ...] }, from CardTagGroups; read only by tag groupings
    def initialize(cards:, grouping: 'type', sort_by: 'mana_value', card_tags: {})
      @cards = cards
      @card_tags = card_tags
      @grouping = GROUPING_OPTIONS.include?(grouping) ? grouping : 'type'
      @sort_by = SORT_OPTIONS.include?(sort_by) ? sort_by : 'mana_value'
    end

    def call
      return {} if @cards.empty?

      # Extract commanders first - they always get their own section
      commanders, other_cards = @cards.partition { |c| c.board_type == 'commander' }

      result = {}
      result['Commander'] = sort_cards(commanders) if commanders.any?

      # Group remaining cards
      grouped = tag_grouping? ? group_by_tags(other_cards) : other_cards.group_by { |card| group_key(card) }
      sorted_groups = sort_groups(grouped)

      # Sort cards within each group and merge
      sorted_groups.each { |group_name, cards| result[group_name] = sort_cards(cards) }

      result
    end

    def self.tag_grouping?(grouping) = TAG_GROUPINGS.key?(grouping)

    private

    def tag_grouping? = self.class.tag_grouping?(@grouping)

    def group_by_tags(cards)
      cards.each_with_object(Hash.new { |h, k| h[k] = [] }) do |card, groups|
        labels = @card_tags[card.magic_card.scryfall_oracle_id].presence || [catch_all_group]
        # a tag someone named Commander must not overwrite the commander section
        labels.each { |label| groups[label == 'Commander' ? 'Commander (tag)' : label] << card }
      end
    end

    def catch_all_group = @grouping == 'tags_broad' ? UNCATEGORIZED : UNTAGGED

    def group_key(card)
      send("group_by_#{@grouping}", card)
    end

    def group_by_type(card)
      card.magic_card.primary_type || 'Other'
    end

    def group_by_mana_value(card)
      mv = card.magic_card.mana_value&.to_i
      mv.nil? ? 'X' : mv.to_s
    end

    def group_by_color(card)
      colors = card.magic_card.colors
      return 'Colorless' if colors.empty?

      colors.map(&:name).sort.join('/')
    end

    def group_by_color_identity(card)
      card.magic_card.color_identity_string.presence || 'Colorless'
    end

    def group_by_rarity(card)
      card.magic_card.rarity&.capitalize || 'Unknown'
    end

    def group_by_set(card)
      card.magic_card.boxset&.name || 'Unknown'
    end

    def group_by_real_vs_proxy(card)
      is_proxy = if card.staged?
                   card.staged_proxy_quantity.positive? || card.staged_proxy_foil_quantity.positive?
                 else
                   card.proxy_quantity.positive? || card.proxy_foil_quantity.positive?
                 end

      is_proxy ? 'Proxy' : 'Real'
    end

    def group_by_none(_card)
      'All Cards'
    end

    def sort_groups(grouped)
      sorter = group_sorter
      grouped.sort_by { |k, cards| sorter.call(k, cards) }.to_h
    end

    def group_sorter = GROUP_SORTERS.fetch(@grouping, DEFAULT_GROUP_SORTER)

    def sort_cards(cards)
      cards.sort_by { |c| card_sort_key(c) }
    end

    # Sorters take the collection card rather than the magic card so price
    # sorting can account for the finish actually in the deck
    def card_sort_key(card)
      [sort_value_for(card), card.magic_card.name.downcase]
    end

    def sort_value_for(card)
      send("sort_by_#{@sort_by}", card)
    end

    def sort_by_name(card)
      card.magic_card.name.downcase
    end

    def sort_by_mana_value(card)
      card.magic_card.mana_value || 99
    end

    def sort_by_price(card)
      card.display_unit_price
    end

    def sort_by_rarity(card)
      RARITY_ORDER.index(card.magic_card.rarity) || 99
    end

    def sort_by_edhrec(card)
      card.magic_card.edhrec_rank || 999_999
    end

    def sort_by_salt(card)
      -(card.magic_card.edhrec_saltiness || 0).to_f
    end
  end
end
