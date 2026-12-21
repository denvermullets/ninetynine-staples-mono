# Puts every change to a collection's cards in its change log, whichever service made it.
module LogsCardChanges
  extend ActiveSupport::Concern

  included do
    after_save { log_card_change(attributes_before_save, attributes) if saved_changes? }
    after_destroy { log_card_change(attributes, nil) }
  end

  # The CollectionChange attributes for this row going from one state to the other, nil when nothing the
  # log shows has changed. Either state can be nil: the row did not exist.
  def change_log_attributes(before, after)
    diff = CollectionChanges::CardDiff.new(before, after)
    return if diff.action.nil?

    # a staged copy is still in its source, so the source is only worth naming when the card goes in
    related = ChangeLog.related || (source_collection if diff.action == 'added')
    { collection_id:, magic_card_id:, card_name: magic_card.name, action: diff.action, details: diff.details,
      reason: ChangeLog.reason, batch_id: ChangeLog.batch_id,
      related_collection_id: related&.id, related_name: related&.name }
  end

  private

  def attributes_before_save
    attributes.merge(saved_changes.transform_values(&:first)) unless previously_new_record?
  end

  def log_card_change(before, after)
    change = change_log_attributes(before, after)
    CollectionChange.create!(change) if change
  end
end
