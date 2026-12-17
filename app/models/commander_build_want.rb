# A commander the user has marked as one they want to build a deck around. Keyed by oracle id, so every
# printing of the card carries the mark - the commanders list shows one printing per name.
class CommanderBuildWant < ApplicationRecord
  belongs_to :user

  validates :scryfall_oracle_id, presence: true, uniqueness: { scope: :user_id }
end
