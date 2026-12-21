# Puts edits to a collection's own details in its change log. Totals, value history and the cover picked
# from the first card are bookkeeping, not something the owner did, so they stay out.
module LogsCollectionChanges
  extend ActiveSupport::Concern

  LOGGED_COLUMNS = %w[name description collection_type visibility bracket_level].freeze

  included do
    # the table's foreign key deletes these along with the collection
    has_many :collection_changes
    after_create { log_collection_change('created') }
    after_update :log_edit
  end

  private

  def log_edit
    edits = saved_changes.slice(*LOGGED_COLUMNS).reject { |_, (before, after)| before.presence == after.presence }
    log_collection_change('edited', edits) if edits.any?
  end

  def log_tag_added(tag)
    log_collection_change('tagged', { tag: tag.name }) if persisted?
  end

  def log_tag_removed(tag)
    log_collection_change('untagged', { tag: tag.name }) if persisted?
  end

  def log_collection_change(action, details = {})
    CollectionChange.create!(collection: self, action:, details:, batch_id: ChangeLog.batch_id)
  end
end
