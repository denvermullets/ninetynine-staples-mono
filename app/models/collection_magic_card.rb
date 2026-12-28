class CollectionMagicCard < ApplicationRecord
  include ResetsDeckBracket
  include LogsCardChanges
  include PlannedOnlyInDigitalDecks

  BOARD_TYPES = %w[mainboard sideboard commander].freeze

  belongs_to :collection
  belongs_to :magic_card
  belongs_to :source_collection, class_name: 'Collection', optional: true

  # a deleted binder row leaves its trade items behind - a finished trade still has to read correctly
  has_many :trade_items, dependent: :nullify

  # Validations
  validates :quantity, :foil_quantity, :proxy_quantity, :proxy_foil_quantity,
            numericality: { greater_than_or_equal_to: 0 }
  validates :staged_quantity, :staged_foil_quantity, :staged_proxy_quantity, :staged_proxy_foil_quantity,
            numericality: { greater_than_or_equal_to: 0 }
  validates :trade_quantity, :trade_foil_quantity, numericality: { greater_than_or_equal_to: 0 }
  validates :trade_quantity, numericality: { less_than_or_equal_to: :quantity }, if: :quantity
  validates :trade_foil_quantity, numericality: { less_than_or_equal_to: :foil_quantity }, if: :foil_quantity
  validates :board_type, inclusion: { in: BOARD_TYPES }, allow_nil: true

  # Copies leaving a row (transfer, adjust, bulk edit, deck-builder finalize) must not leave more
  # marked for trade than are still owned. Runs before validation so a plain decrement clamps
  # rather than failing the <= check above. Only the trade columns the caller did not touch are
  # clamped - an explicit over-set is still rejected by validation.
  before_validation :clamp_trade_quantities

  # How many copies a deck row puts in play: finish and proxy don't matter in a game. Qualified so it
  # survives a join
  PLAYABLE_QUANTITY_SQL = 'COALESCE(collection_magic_cards.quantity, 0) + ' \
                          'COALESCE(collection_magic_cards.foil_quantity, 0) + ' \
                          'collection_magic_cards.proxy_quantity + collection_magic_cards.proxy_foil_quantity'.freeze
  STAGED_QUANTITY_SQL = 'collection_magic_cards.staged_quantity + collection_magic_cards.staged_foil_quantity + ' \
                        'collection_magic_cards.staged_proxy_quantity + ' \
                        'collection_magic_cards.staged_proxy_foil_quantity'.freeze
  # a staged row holds its copies in the staged_* columns until it is finalized
  DECKLIST_QUANTITY_SQL = "CASE WHEN collection_magic_cards.staged THEN #{STAGED_QUANTITY_SQL} " \
                          "ELSE #{PLAYABLE_QUANTITY_SQL} END".freeze

  # Scopes
  scope :commanders, -> { where(board_type: 'commander') }

  # Build mode scopes
  scope :staged, -> { where(staged: true) }
  scope :finalized, -> { where(staged: false) }
  scope :needed, -> { where(needed: true) }
  scope :owned, -> { where(needed: false) }
  scope :from_collection, -> { where.not(source_collection_id: nil) }
  scope :planned, -> { staged.where(source_collection_id: nil) }

  # Trade scopes - proxies are never tradeable, and only finalized owned copies can be offered
  scope :tradeable, -> { finalized.owned.where('trade_quantity > 0 OR trade_foil_quantity > 0') }
  # everything a trade could ask for, listed or not; `unlisted` is the part of it off the trade list
  scope :offerable, lambda {
    finalized.owned.where('collection_magic_cards.quantity > 0 OR collection_magic_cards.foil_quantity > 0')
  }
  scope :unlisted, -> { where(trade_quantity: 0, trade_foil_quantity: 0) }

  # { collection_id => card count } for the given decks. The game client plays the deck as it is being
  # built, so every row counts: owned, needed, and staged ones the deck builder hasn't finalized
  def self.decklist_counts(collection_ids)
    where(collection_id: collection_ids).group(:collection_id).sum(Arel.sql(DECKLIST_QUANTITY_SQL))
  end

  # Helper methods
  def total_regular
    quantity + proxy_quantity
  end

  def total_foil
    foil_quantity + proxy_foil_quantity
  end

  # Display type detection (handles staged vs finalized cards)
  def display_foil?
    if staged?
      staged_foil_quantity.positive? || staged_proxy_foil_quantity.positive?
    else
      foil_quantity.positive? || proxy_foil_quantity.positive?
    end
  end

  def display_proxy?
    if staged?
      staged_proxy_quantity.positive? || staged_proxy_foil_quantity.positive?
    else
      proxy_quantity.positive? || proxy_foil_quantity.positive?
    end
  end

  def real_value
    (quantity * magic_card.normal_price.to_f) + (foil_quantity * magic_card.foil_price.to_f)
  end

  def proxy_value
    ((proxy_quantity || 0) * magic_card.proxy_normal_price) +
      ((proxy_foil_quantity || 0) * magic_card.proxy_foil_price)
  end

  # True when every copy on this row is a foil (regular or proxy)
  def foil_only?
    breakdown = display_quantity_breakdown
    breakdown.any? && breakdown.keys.all? { |finish| finish.to_s.end_with?('foil') }
  end

  # Price shown in the deck list. Rows holding only foils price as foil; mixed
  # rows fall back to the regular price since the quantity breakdown already
  # shows the split.
  def display_unit_price
    return magic_card.foil_price.to_f if foil_only? && magic_card.foil_price.to_f.positive?

    magic_card.display_price.to_f
  end

  # Value for deck builder display - summed per finish so group subtotals
  # agree with the foil-aware deck totals
  def display_value
    display_quantity_breakdown.sum do |finish, qty|
      qty * unit_price_for(finish)
    end
  end

  def staged_real_value
    (staged_quantity * magic_card.normal_price.to_f) + (staged_foil_quantity * magic_card.foil_price.to_f)
  end

  def staged_proxy_value
    (staged_proxy_quantity * magic_card.proxy_normal_price) + (staged_proxy_foil_quantity * magic_card.proxy_foil_price)
  end

  # Build mode methods

  # What stops Finalize from moving this staged row out of its source, set by DeckBuilder::LoadCards
  # from DeckBuilder::SourceShortfall; nil when the source still covers it
  attr_accessor :source_issue

  # Whether the owner has a copy of this planned card outside the deck, also set by DeckBuilder::LoadCards
  attr_accessor :owned_elsewhere

  def planned?
    staged? && source_collection_id.nil?
  end

  def from_owned_collection?
    staged? && source_collection_id.present?
  end

  def total_staged
    staged_quantity + staged_foil_quantity + staged_proxy_quantity + staged_proxy_foil_quantity
  end

  # the copies this row puts in a decklist - DECKLIST_QUANTITY_SQL in Ruby
  def decklist_quantity
    staged? ? total_staged : quantity.to_i + foil_quantity.to_i + proxy_quantity + proxy_foil_quantity
  end

  # whether any of decklist_quantity's copies is a foil, real or proxy
  def decklist_foil?
    foils = staged? ? staged_foil_quantity + staged_proxy_foil_quantity : foil_quantity.to_i + proxy_foil_quantity
    foils.positive?
  end

  def display_quantity
    staged? ? total_staged : (total_regular + total_foil)
  end

  def display_quantity_breakdown
    raw = if staged?
            { regular: staged_quantity, foil: staged_foil_quantity,
              proxy: staged_proxy_quantity, proxy_foil: staged_proxy_foil_quantity }
          else
            { regular: quantity, foil: foil_quantity,
              proxy: proxy_quantity || 0, proxy_foil: proxy_foil_quantity || 0 }
          end
    raw.select { |_, v| v.positive? }
  end

  def available_swap?(user)
    needed? && magic_card.user_owned_copies(user).any?
  end

  def commander?
    board_type == 'commander'
  end

  def tradeable?
    !staged? && !needed? && (trade_quantity.positive? || trade_foil_quantity.positive?)
  end

  def total_trade
    trade_quantity + trade_foil_quantity
  end

  private

  def clamp_trade_quantities
    clamp_trade_count(:trade_quantity, :quantity)
    clamp_trade_count(:trade_foil_quantity, :foil_quantity)
  end

  def clamp_trade_count(trade_attr, owned_attr)
    return if will_save_change_to_attribute?(trade_attr)

    self[trade_attr] = [self[trade_attr].to_i, self[owned_attr].to_i].min
  end

  def unit_price_for(finish)
    case finish
    when :foil then foil_price_with_fallback
    when :proxy then magic_card.proxy_normal_price
    when :proxy_foil then magic_card.proxy_foil_price
    else magic_card.display_price.to_f
    end
  end

  def foil_price_with_fallback
    magic_card.foil_price.to_f.positive? ? magic_card.foil_price.to_f : magic_card.display_price.to_f
  end
end
