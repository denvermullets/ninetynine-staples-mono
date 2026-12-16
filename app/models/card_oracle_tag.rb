# A tag applied to a card, per oracle id rather than per printing. Scryfall rows are owned by the ingest
# and replaced every run; user rows are never touched by it.
#
# A user row is private to its user: only they see it on the card, in autocomplete and in otag: search.
# Two users can each put the same tag on the same card, so user rows are unique per user.
class CardOracleTag < ApplicationRecord
  SOURCES = OracleTag::SOURCES

  belongs_to :oracle_tag
  belongs_to :user, optional: true

  validates :scryfall_oracle_id, presence: true
  validates :source, inclusion: { in: SOURCES }

  scope :from_scryfall, -> { where(source: 'scryfall') }
  scope :from_users, -> { where(source: 'user') }
  # what one person sees on a card: Scryfall's tags plus their own (nil sees Scryfall's alone)
  scope :visible_to, ->(user) { where(source: 'scryfall').or(where(source: 'user', user_id: user&.id)) }

  # Scryfall's curated tags lead; anything users added follows.
  scope :ordered, lambda {
    joins(:oracle_tag)
      .order(Arel.sql("CASE card_oracle_tags.source WHEN 'scryfall' THEN 0 ELSE 1 END"))
      .order('oracle_tags.label')
  }
end
