module Collections
  # The SQL twin of GroupCards: how many cards fall in each group, and the filter that narrows a
  # relation to one group, without instantiating a single card. Group labels and order match
  # GroupCards exactly, so a header drawn from #call lines up with the cards a group frame loads.
  class GroupCounts < Service
    UNKNOWN_RARITY = 'Unknown'.freeze

    RARITY_SQL = "COALESCE(INITCAP(magic_cards.rarity), '#{UNKNOWN_RARITY}')".freeze

    COLOR_COUNT_SQL =
      '(SELECT COUNT(*) FROM magic_card_colors WHERE magic_card_colors.magic_card_id = magic_cards.id)'.freeze

    # colors.name holds MTGJSON letters; Color::NAMES spells them out. Anything unmapped falls
    # through as the raw name, same as Color#display_name
    COLOR_NAME_SQL = <<~SQL.squish.freeze
      (SELECT CASE colors.name #{Color::NAMES.map { |code, name| "WHEN '#{code}' THEN '#{name}'" }.join(' ')} ELSE colors.name END
         FROM magic_card_colors JOIN colors ON colors.id = magic_card_colors.color_id
        WHERE magic_card_colors.magic_card_id = magic_cards.id LIMIT 1)
    SQL

    COLOR_SQL = <<~SQL.squish.freeze
      CASE #{COLOR_COUNT_SQL} WHEN 0 THEN 'Colorless' WHEN 1 THEN #{COLOR_NAME_SQL} ELSE 'Multicolor' END
    SQL

    KEY_SQL = { 'rarity' => RARITY_SQL, 'color' => COLOR_SQL }.freeze

    ORDERS = {
      'rarity' => GroupCards::RARITY_ORDER.map(&:capitalize),
      'color' => GroupCards::COLOR_ORDER
    }.freeze

    def self.groupable?(grouping)
      KEY_SQL.key?(grouping)
    end

    # the cards of a single group, for the frame that renders it
    def self.within(cards:, grouping:, group:)
      # the key expression is one of our own constants, and the group is bound as a value
      cards.where(Arel.sql(KEY_SQL.fetch(grouping)).eq(group))
    end

    def initialize(cards:, grouping:)
      @cards = cards
      @grouping = grouping
    end

    # { 'Mythic' => 12, 'Rare' => 80, ... } in GroupCards order; {} when the grouping isn't SQL-backed
    def call
      return {} unless self.class.groupable?(@grouping)

      counts = @cards.reorder(nil).group(Arel.sql(KEY_SQL.fetch(@grouping))).count
      counts.sort_by { |key, _| sort_key(key) }.to_h
    end

    private

    def sort_key(key)
      [ORDERS.fetch(@grouping).index(key) || 999, key]
    end
  end
end
