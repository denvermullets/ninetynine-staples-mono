# The change log's entries, newest first. An entry is one batch - everything a single request, job or
# import did - with only its first PREVIEW changes loaded, since an import can hold thousands.
module CollectionChanges
  class Timeline
    PREVIEW = 10

    Entry = Data.define(:batch_id, :size, :changes) do
      def created_at = changes.last.created_at
      def hidden = size - changes.size
    end

    def initialize(collection:)
      @changes = CollectionChange.where(collection_id: collection.id)
    end

    def count
      @changes.distinct.count(:batch_id)
    end

    # one row per batch, for the caller to page
    def batches
      @changes.group(:batch_id).order(Arel.sql('MAX(id) DESC')).select('batch_id, COUNT(*) AS size')
    end

    def entries(batches)
      changes = preview(batches.map(&:batch_id)).group_by(&:batch_id)
      batches.map { |batch| Entry.new(batch_id: batch.batch_id, size: batch.size, changes: changes[batch.batch_id]) }
    end

    private

    def preview(batch_ids)
      ranked = @changes.where(batch_id: batch_ids)
                       .select('id, ROW_NUMBER() OVER (PARTITION BY batch_id ORDER BY id) AS position')
      CollectionChange.where("id IN (SELECT id FROM (#{ranked.to_sql}) ranked WHERE position <= ?)", PREVIEW)
                      .includes(:related_collection, magic_card: :boxset).order(:id)
                      .tap { |changes| PreviousPrintings.call(changes: changes) }
    end
  end
end
