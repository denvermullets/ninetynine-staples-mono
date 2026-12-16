# The tag groups each deck card belongs to, for GroupCards' tag groupings: { scryfall_oracle_id => [label, ...] }.
#
#   specific - the card's own Scryfall tags
#   broad    - a short, fixed set of deckbuilding categories. Each is one or more Scryfall tags matched through
#              oracle_tag_ancestors, the way otag: matches, so removal-destroy counts as Removal. Rolling up to
#              the top of Scryfall's hierarchy instead leaves ~900 tops, and a 66-card deck still had 118 groups.
#   mine     - the viewer's own tags, which are private to them; nobody signed in has none
#
# Hidden (disabled) tags are left out at both ends: a card tagged only with a hidden tag is untagged, and a
# hidden umbrella tag does not collect its children. Cards with no tags have no key.
module DeckBuilder
  class CardTagGroups < Service
    MODES = %w[broad specific mine].freeze

    # Left out on purpose: evasion (every flyer) and burn (mostly Removal again) are too common to group by.
    BROAD_CATEGORIES = {
      'Ramp' => %w[ramp mana-rock mana-dork],
      'Card Advantage' => %w[card-advantage],
      'Removal' => %w[removal],
      'Board Wipes' => %w[sweeper],
      'Counterspells' => %w[counterspell],
      'Tutors' => %w[tutor],
      'Protection' => %w[protection],
      'Recursion' => %w[recursion],
      'Token Makers' => %w[repeatable-token-generator],
      'Sacrifice Outlets' => %w[sacrifice-outlet],
      'Lifegain' => %w[lifegain],
      'Hand Disruption' => %w[hand-disruption],
      'Mill' => %w[mill],
      'Flicker' => %w[flicker],
      'Copy' => %w[copy],
      'Cost Reducers' => %w[cost-reducer],
      'Anthems' => %w[anthem],
      'Extra Turns' => %w[extra-turn],
      'Alt Win Cons' => %w[alternate-win-condition],
      'Fogs' => %w[fog]
    }.freeze

    def initialize(oracle_ids:, mode:, user: nil)
      @oracle_ids = oracle_ids.compact.uniq
      @mode = mode
      @user = user
    end

    def call
      return {} if @oracle_ids.empty? || !MODES.include?(@mode)
      return {} if @mode == 'mine' && @user.nil?

      rows.each_with_object(Hash.new { |h, k| h[k] = [] }) do |(oracle_id, label), groups|
        groups[oracle_id] << label
      end.transform_values(&:uniq)
    end

    private

    def rows
      case @mode
      when 'broad' then broad_rows
      when 'specific' then direct_tags.from_scryfall.pluck('card_oracle_tags.scryfall_oracle_id', 'oracle_tags.label')
      when 'mine' then direct_tags.from_users.where(user_id: @user.id)
                                  .pluck('card_oracle_tags.scryfall_oracle_id', 'oracle_tags.label')
      end
    end

    def direct_tags
      CardOracleTag.joins(:oracle_tag).merge(OracleTag.enabled).where(scryfall_oracle_id: @oracle_ids)
    end

    # A category whose tags Scryfall renamed or an admin hid simply matches nothing.
    def broad_rows
      category_by_tag_id = OracleTag.enabled.where(slug: BROAD_CATEGORIES.values.flatten).to_h do |tag|
        [tag.id, BROAD_CATEGORIES.find { |_, slugs| slugs.include?(tag.slug) }.first]
      end

      direct_tags.from_scryfall
                 .joins('JOIN oracle_tag_ancestors ' \
                        'ON oracle_tag_ancestors.descendant_id = card_oracle_tags.oracle_tag_id')
                 .where(oracle_tag_ancestors: { ancestor_id: category_by_tag_id.keys })
                 .distinct
                 .pluck('card_oracle_tags.scryfall_oracle_id', 'oracle_tag_ancestors.ancestor_id')
                 .map { |oracle_id, tag_id| [oracle_id, category_by_tag_id[tag_id]] }
    end
  end
end
