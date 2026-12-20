class GameChanger < ApplicationRecord
  include ResetsDetectedBrackets

  # The official categories. Each card sits in exactly one, even where it arguably fits two.
  CATEGORIES = {
    'disruption' => 'Disruption',
    'tutor' => 'Tutor',
    'resource_advantage' => 'Resource Advantage',
    'fast_mana' => 'Permanent Fast Mana',
    'combo_piece' => 'Combo Piece'
  }.freeze

  validates :oracle_id, presence: true, uniqueness: true
  validates :card_name, presence: true
  validates :category, inclusion: { in: CATEGORIES.keys }, allow_nil: true

  normalizes :category, with: :presence.to_proc

  scope :alphabetical, -> { order(:card_name) }
  scope :for_cards, ->(oracle_ids) { where(oracle_id: oracle_ids) }

  def category_label = CATEGORIES[category]
end
