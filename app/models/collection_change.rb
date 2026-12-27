# One line of a collection's (or deck's) change log: a card added, removed or changed, or an edit to the
# collection itself. Written by the LogsCardChanges and LogsCollectionChanges callbacks in the same
# transaction as the change. A write that skips callbacks (update_all, delete_all) has to log for itself,
# as Collections::Merge does.
#
# card_name and related_name are copies, so a line still reads once the card or collection is gone.
# `details` holds [before, after] pairs - see CollectionChanges::CardDiff for a card's.
class CollectionChange < ApplicationRecord
  CARD_ACTIONS = %w[added removed changed].freeze
  COLLECTION_ACTIONS = %w[created edited tagged untagged].freeze
  REASONS = %w[transfer finalize import decklist precon merge trade].freeze

  belongs_to :collection
  belongs_to :magic_card, optional: true
  belongs_to :related_collection, class_name: 'Collection', optional: true

  validates :action, inclusion: { in: CARD_ACTIONS + COLLECTION_ACTIONS }
  validates :reason, inclusion: { in: REASONS }, allow_nil: true

  # the printing a swap replaced, once CollectionChanges::PreviousPrintings has looked it up
  attr_accessor :previous_card

  def card?
    CARD_ACTIONS.include?(action)
  end

  def printing_swap?
    details.key?('printing')
  end
end
