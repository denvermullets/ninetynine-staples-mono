# Merging one of the user's collections into another, from a collection card's menu. The modal picks the
# other collection and which of the two stays; Collections::Merge does the work in a job.
class CollectionMergesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_collections

  def new
    render partial: 'collection_merges/modal', locals: { collection: @collection, others: @others }
  end

  def create
    other = @others.find { |collection| collection.id == params[:other_collection_id].to_i }
    raise ActiveRecord::RecordNotFound unless other && %w[this other].include?(params[:keep])

    kept, absorbed = params[:keep] == 'this' ? [@collection, other] : [other, @collection]
    MergeCollectionsJob.perform_later(kept.id, absorbed.id, current_user.id)

    render turbo_stream: queued_streams(kept, absorbed)
  end

  private

  # the job deletes the absorbed collection later; hide its card now so the page doesn't wait on it
  def queued_streams(kept, absorbed)
    message = "Merging \"#{absorbed.name}\" into \"#{kept.name}\""
    [
      turbo_stream.remove("collection_card_#{absorbed.id}"),
      turbo_stream.update('collection_modal', ''),
      turbo_stream.append('toasts', partial: 'shared/broadcast_toast', locals: { message: message, type: 'success' })
    ]
  end

  # decks are not mergeable, on either side
  def set_collections
    mergeable = current_user.ordered_collections.reject { |c| Collection.deck_type?(c.collection_type) }
    @collection = mergeable.find { |c| c.id == params[:collection_id].to_i }
    raise ActiveRecord::RecordNotFound unless @collection

    @others = mergeable - [@collection]
  end
end
