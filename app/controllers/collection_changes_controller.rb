# The change log of one of the signed-in user's collections or decks. With `batch`, every change in that
# one entry, for the entries too long for the main list.
#
# A page of its own, or just the list for the turbo frame at the bottom of a deck's page.
class CollectionChangesController < ApplicationController
  ENTRIES_PER_PAGE = 25
  CHANGES_PER_PAGE = 100

  before_action :authenticate_user!

  def index
    @collection = current_user.collections.find(params[:collection_id])
    params[:batch].present? ? load_batch : load_timeline
    render partial: 'frame', locals: frame_locals if turbo_frame_request?
  end

  private

  def frame_locals
    { collection: @collection, entries: @entries, changes: @changes, pagy: @pagy }
  end

  def load_timeline
    timeline = CollectionChanges::Timeline.new(collection: @collection)
    @pagy, batches = pagy(:offset, timeline.batches, count: timeline.count, limit: ENTRIES_PER_PAGE)
    @entries = timeline.entries(batches)
  end

  def load_batch
    changes = @collection.collection_changes.where(batch_id: params[:batch])
                         .includes(:related_collection, magic_card: :boxset).order(:id)
    @pagy, @changes = pagy(:offset, changes, limit: CHANGES_PER_PAGE)
    CollectionChanges::PreviousPrintings.call(changes: @changes)
  end
end
