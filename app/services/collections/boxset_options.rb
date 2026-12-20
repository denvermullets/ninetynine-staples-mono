module Collections
  class BoxsetOptions < Service
    def initialize(collections:, collection_id: nil)
      @collections = collections
      @collection_id = collection_id
    end

    def call
      boxset_ids = load_collection_boxset_ids
      Boxset.where(id: boxset_ids).map do |boxset|
        keyrune = boxset.keyrune_code&.downcase || 'default'
        { id: boxset.id, name: boxset.name, code: boxset.code, keyrune_code: keyrune }
      end
    end

    private

    def load_collection_boxset_ids
      return all_collection_boxset_ids unless @collection_id.present?

      single_collection_boxset_ids
    end

    def single_collection_boxset_ids
      MagicCard.joins(:collection_magic_cards)
               .where(collection_magic_cards: { collection_id: @collection_id })
               .distinct
               .pluck(:boxset_id)
               .compact
    end

    def all_collection_boxset_ids
      MagicCard.joins(:collection_magic_cards)
               .where(collection_magic_cards: { collection_id: @collections.select(:id) })
               .distinct
               .pluck(:boxset_id)
               .compact
    end
  end
end
