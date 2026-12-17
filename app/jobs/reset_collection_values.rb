# job rebuilds every collection's rollup columns from the cards it holds. The incremental write paths
# only ever apply deltas, so this is the repair for any drift they leave behind
class ResetCollectionValues < ApplicationJob
  queue_as :collection_updates

  def perform
    Collection.find_each { |collection| Collections::UpdateTotals.call(collection:) }
  end
end
