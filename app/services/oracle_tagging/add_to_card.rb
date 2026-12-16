# A signed-in user tags a card, privately: nobody else sees the tagging. The value is whatever they typed
# or picked: an existing tag's slug, label or alias is reused, preferring Scryfall's; anything else becomes
# a new user tag with a Scryfall-style slug.
#
# Tags hang off the oracle id, so tagging one printing tags them all. A card that already carries the tag,
# from Scryfall or from this user, is left alone. Another user's tagging does not count - it is invisible
# to this one.
module OracleTagging
  class AddToCard < Service
    MAX_LENGTH = 60

    def initialize(user:, magic_card:, value:)
      @user = user
      @magic_card = magic_card
      @value = value.to_s.squish
    end

    def call
      return { error: 'This card cannot be tagged.' } if @magic_card.scryfall_oracle_id.blank?
      return { error: 'Enter a tag.' } if slug.blank?
      return { error: "Tags are at most #{MAX_LENGTH} characters." } if slug.length > MAX_LENGTH

      tag = OracleTag.resolve(@value) || OracleTag.find_by(slug:) || create_tag
      return { error: "The #{tag.label} tag has been hidden." } if tag.disabled?

      { success: true, name: tag.label, added: tag_card(tag) }
    end

    private

    # lowercase and hyphenated, like Scryfall's: "Mana Rock!" -> "mana-rock"
    def slug
      @slug ||= @value.downcase.gsub(/[^a-z0-9]+/, '-').delete_prefix('-').delete_suffix('-')
    end

    def create_tag
      OracleTag.create!(slug:, label: slug.tr('-', ' '), source: 'user', created_by: @user)
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      # someone created the same slug between the lookup and the insert
      OracleTag.find_by!(slug:)
    end

    # -> false when the card already had it
    def tag_card(tag)
      return false if CardOracleTag.visible_to(@user)
                                   .exists?(oracle_tag: tag, scryfall_oracle_id: @magic_card.scryfall_oracle_id)

      CardOracleTag.create!(oracle_tag: tag, scryfall_oracle_id: @magic_card.scryfall_oracle_id,
                            source: 'user', user: @user)
      true
    rescue ActiveRecord::RecordNotUnique
      false
    end
  end
end
