class Collection < ApplicationRecord
  include LogsCollectionChanges
  include DigitalDeck

  validates :name, presence: true
  validates :bracket_level, numericality: { only_integer: true, in: 1..5 }, allow_nil: true

  belongs_to :user
  belongs_to :cover_card, class_name: 'MagicCard', optional: true

  has_many :collection_magic_cards
  has_many :magic_cards, through: :collection_magic_cards
  has_many :sourced_deck_cards, class_name: 'CollectionMagicCard', foreign_key: :source_collection_id
  has_many :collection_tags, dependent: :destroy
  has_many :tags, through: :collection_tags, after_add: :log_tag_added, after_remove: :log_tag_removed
  has_many :tracked_decks, dependent: :nullify
  has_many :deck_combos, dependent: :destroy
  has_many :combos, through: :deck_combos
  # a rule scoped to this collection would silently widen to every collection if nullified
  has_many :price_alerts, dependent: :destroy

  scope :by_user, ->(id) { where(user_id: id) }
  scope :by_type, ->(type) { where(collection_type: type) }
  scope :decks, -> { where('collection_type = ? OR collection_type LIKE ?', 'deck', '%_deck') }
  # public: listed everywhere. unlisted: open to anyone with the link, listed nowhere - not on the
  # owner's pages, not in their totals, not in trade discovery. private: its owner only.
  VISIBILITIES = %w[public unlisted private].freeze
  validates :visibility, inclusion: { in: VISIBILITIES }

  # the collections a stranger may see in a list or a total
  scope :publicly_listed, -> { where(visibility: 'public') }
  # the collections a stranger may open by id
  scope :viewable_by_link, -> { where.not(visibility: 'private') }

  def self.deck_type?(type)
    type == 'deck' || type&.end_with?('_deck')
  end

  # detected_bracket_level is what DeckRules::DetectBracket last said, nil when it has to be asked again.
  # (bracket_level is the owner's own call.) Both go straight to the database: a loaded deck may hold an
  # old level, and neither should bump updated_at, which the decks index sorts by.
  def self.save_detected_bracket(level)
    where('collections.detected_bracket_level IS DISTINCT FROM ?', level).update_all(detected_bracket_level: level)
  end

  def self.clear_detected_brackets
    where.not(detected_bracket_level: nil).update_all(detected_bracket_level: nil)
  end

  # Helper methods for proxy tracking
  def total_estimated_value
    total_value + proxy_total_value
  end

  def total_cards
    total_quantity + total_foil_quantity + total_proxy_quantity + total_proxy_foil_quantity
  end

  def total_real_cards
    total_quantity + total_foil_quantity
  end

  def total_proxy_cards
    total_proxy_quantity + total_proxy_foil_quantity
  end

  # Build mode methods
  def deck?
    collection_type == 'deck'
  end

  # a digital deck's cards stay staged for good, so there is never anything to finalize
  def in_build_mode?
    !digital_deck? && collection_magic_cards.staged.exists?
  end

  def staged_cards_count
    collection_magic_cards.staged.sum(:staged_quantity) +
      collection_magic_cards.staged.sum(:staged_foil_quantity)
  end

  def needed_cards_count
    collection_magic_cards.needed.sum(:quantity) +
      collection_magic_cards.needed.sum(:foil_quantity)
  end

  def owned_cards_count
    total_quantity + total_foil_quantity
  end

  def commanders
    collection_magic_cards.commanders.includes(:magic_card)
  end

  def tradeable_cards
    collection_magic_cards.tradeable
  end

  def commander_deck?
    collection_type == 'commander_deck'
  end

  # The Spellbook check is a snapshot of the deck at combos_checked_at, so any card added or changed
  # since then means the combos - and the pieces missing from them - may no longer be true.
  def combos_stale?
    return true unless combos_checked_at

    collection_magic_cards.where('created_at > :t OR updated_at > :t', t: combos_checked_at).exists?
  end

  def publicly_listed?
    visibility == 'public'
  end

  def unlisted?
    visibility == 'unlisted'
  end

  def hidden?
    visibility == 'private'
  end

  def display_cover_card
    cover_card
  end

  def deletable?
    collection_magic_cards.where(staged: false).empty?
  end

  # Aggregate collection history across multiple collections
  # Returns a hash of date => total_value
  def self.aggregate_history(collections)
    aggregated = {}

    collections.each do |collection|
      next unless collection.collection_history.present?

      collection.collection_history.each do |date, value|
        aggregated[date] ||= 0.0
        aggregated[date] += value.to_f
      end
    end

    # Sort by date
    aggregated.sort.to_h
  end
end
