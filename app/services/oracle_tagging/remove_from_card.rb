# Takes a user tag off a card. User tags are private, so only the user who added it may; Scryfall's
# taggings belong to the ingest and are never removed here (an admin hides a bad Scryfall tag by disabling
# it instead).
#
# A user-created tag left on no card, by anyone, is deleted with its last tagging so abandoned names do not
# pile up. A tag that came from Scryfall and was converted by the ingest is treated the same way.
module OracleTagging
  class RemoveFromCard < Service
    def initialize(user:, card_oracle_tag:)
      @user = user
      @card_oracle_tag = card_oracle_tag
    end

    def call
      return { error: 'Only tags added by users can be removed.' } unless @card_oracle_tag.source == 'user'
      return { error: 'You can only remove tags you added.' } unless self.class.allowed?(@user, @card_oracle_tag)

      tag = @card_oracle_tag.oracle_tag
      ActiveRecord::Base.transaction do
        @card_oracle_tag.destroy!
        tag.destroy! if tag.source == 'user' && !tag.card_oracle_tags.exists?
      end

      { success: true, name: tag.label }
    end

    def self.allowed?(user, card_oracle_tag)
      return false if user.nil? || card_oracle_tag.source != 'user'

      card_oracle_tag.user_id == user.id
    end
  end
end
