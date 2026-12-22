# Folds one collection into another: every row of `absorbed` ends up in `kept`, then `absorbed` is gone.
#
# A printing both hold becomes one row with the copies added together, so nothing that looks a row up by
# printing finds only half of them. Everything else pointing at the absorbed collection or its rows
# follows the cards: trade items, deck builder cards staged from it, price alerts scoped to it, and its
# value history. `kept` keeps its own name, description, visibility and tags.
#
# Decks are refused: their boards and staged cards mean something a merge would lose.
module Collections
  class Merge < Service
    QUANTITIES = %i[quantity foil_quantity proxy_quantity proxy_foil_quantity trade_quantity
                    trade_foil_quantity].freeze
    # what an alert remembers rather than what it watches for
    ALERT_STATE = %w[id collection_id last_side last_fired_at last_evaluated_on created_at updated_at].freeze

    def initialize(kept_id:, absorbed_id:, user:)
      @kept_id = kept_id.to_i
      @absorbed_id = absorbed_id.to_i
      @user = user
    end

    def call
      Collection.transaction do
        lock_collections
        error = guard
        next { success: false, error: error } if error

        merge
        { success: true, kept: @kept, absorbed_name: @absorbed.name }
      end
    end

    private

    # in id order, so two merges of the same pair queue up instead of deadlocking. Holding both also
    # stops a card being added to the absorbed collection halfway through
    def lock_collections
      locked = @user.collections.where(id: [@kept_id, @absorbed_id]).order(:id).lock.index_by(&:id)
      @kept = locked[@kept_id]
      @absorbed = locked[@absorbed_id]
    end

    def guard
      return 'Pick two different collections to merge.' if @kept_id == @absorbed_id
      return 'One of those collections no longer exists.' unless @kept && @absorbed

      'Decks cannot be merged.' if [@kept, @absorbed].any? { |c| Collection.deck_type?(c.collection_type) }
    end

    def merge
      ChangeLog.track(reason: 'merge', related: @absorbed) do
        fold_shared_printings
        move_remaining_rows
      end
      CollectionMagicCard.where(source_collection_id: @absorbed.id).update_all(source_collection_id: @kept.id)
      move_price_alerts
      @kept.update!(collection_history: Collection.aggregate_history([@kept, @absorbed]),
                    cover_card_id: @kept.cover_card_id || @absorbed.cover_card_id)
      @absorbed.destroy!
      UpdateTotals.call(collection: @kept)
    end

    # only rows the user holds: a staged or needed row is not a copy, so it moves over as it is
    def fold_shared_printings
      kept_rows = owned_rows(@kept).order(id: :desc).index_by(&:magic_card_id)
      shared = owned_rows(@absorbed).where(magic_card_id: owned_rows(@kept).select(:magic_card_id))

      folded = shared.includes(:trade_items).map do |row|
        fold(row, kept_rows.fetch(row.magic_card_id))
        row.id
      end
      CollectionMagicCard.where(id: folded).delete_all
    end

    def owned_rows(collection)
      CollectionMagicCard.where(collection_id: collection.id).finalized.owned
    end

    def fold(row, into)
      sums = QUANTITIES.index_with { |column| into[column].to_i + row[column].to_i }
      into.update!(card_uuid: into.card_uuid || row.card_uuid, **sums)
      return if row.trade_items.empty?

      TradeItem.where(collection_magic_card_id: row.id).update_all(collection_magic_card_id: into.id)
    end

    def move_remaining_rows
      rows = CollectionMagicCard.where(collection_id: @absorbed.id)
      log_moved_rows(rows)
      rows.update_all(collection_id: @kept.id, updated_at: Time.current)
    end

    # update_all skips the callback that logs a card arriving
    def log_moved_rows(rows)
      rows.includes(:magic_card).find_in_batches do |batch|
        changes = batch.filter_map { |row| row.change_log_attributes(nil, row.attributes) }
        CollectionChange.insert_all!(changes.map { |change| change.merge(collection_id: @kept.id) }) if changes.any?
      end
    end

    # an alert the kept collection already has would notify twice, so it goes with the absorbed one
    def move_price_alerts
      existing = PriceAlert.where(collection_id: @kept.id).map { |alert| alert_rule(alert) }
      moving = PriceAlert.where(collection_id: @absorbed.id).reject { |alert| existing.include?(alert_rule(alert)) }

      PriceAlert.where(id: moving.map(&:id)).update_all(collection_id: @kept.id)
    end

    def alert_rule(alert)
      alert.attributes.except(*ALERT_STATE)
    end
  end
end
