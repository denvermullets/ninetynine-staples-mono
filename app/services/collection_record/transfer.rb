# this service transfers cards from one collection to another
module CollectionRecord
  # Transfer service handles complex card movement between collections with quantity validation,
  # price calculations, and atomic updates. The logic is cohesive and further extraction would
  # reduce clarity. Price calculations have already been extracted.
  class Transfer < Service
    include PriceCalculator

    def initialize(params:)
      @magic_card = MagicCard.find(params[:magic_card_id])
      @from_collection = Collection.find(params[:from_collection_id])
      @to_collection = Collection.find(params[:to_collection_id])
      @quantity = [params[:quantity].to_i, 0].max
      @foil_quantity = [params[:foil_quantity].to_i, 0].max
      @proxy_quantity = [params[:proxy_quantity].to_i, 0].max
      @proxy_foil_quantity = [params[:proxy_foil_quantity].to_i, 0].max
      @card_uuid = params[:card_uuid]
    end

    def call
      return { success: false, error: 'No cards to transfer' } if nothing_to_transfer?

      ActiveRecord::Base.transaction do
        from_card = find_source_card
        return { success: false, error: 'Card not found in source collection' } unless from_card
        return { success: false, error: 'Not enough cards to transfer' } unless sufficient_quantity?(from_card)

        ChangeLog.track(reason: 'transfer', related: @to_collection) { update_source_collection(from_card) }
        ChangeLog.track(reason: 'transfer', related: @from_collection) do
          update_destination_collection(from_card.card_uuid)
        end

        success_response
      end
    rescue ActiveRecord::RecordNotFound => e
      { success: false, error: "Error: #{e.message}" }
    rescue StandardError => e
      { success: false, error: "Transfer failed: #{e.message}" }
    end

    private

    def nothing_to_transfer?
      @quantity.zero? && @foil_quantity.zero? && @proxy_quantity.zero? && @proxy_foil_quantity.zero?
    end

    # rows are keyed by printing too, so narrow when the caller knows which one it wants.
    # order(:id) keeps the fallback deterministic for callers that don't pass a card_uuid.
    def find_source_card
      records = CollectionMagicCard.where(collection: @from_collection, magic_card: @magic_card)
      records = records.where(card_uuid: @card_uuid) if @card_uuid.present?

      records.order(:id).first
    end

    def sufficient_quantity?(from_card)
      @quantity <= from_card.quantity && @foil_quantity <= from_card.foil_quantity &&
        @proxy_quantity <= from_card.proxy_quantity && @proxy_foil_quantity <= from_card.proxy_foil_quantity
    end

    def update_source_collection(from_card)
      new_quantity = from_card.quantity - @quantity
      new_foil_quantity = from_card.foil_quantity - @foil_quantity
      new_proxy_quantity = from_card.proxy_quantity - @proxy_quantity
      new_proxy_foil_quantity = from_card.proxy_foil_quantity - @proxy_foil_quantity

      if new_quantity.zero? && new_foil_quantity.zero? && new_proxy_quantity.zero? && new_proxy_foil_quantity.zero?
        remove_from_source(from_card)
      else
        decrease_source_quantity(from_card, new_quantity, new_foil_quantity, new_proxy_quantity,
                                 new_proxy_foil_quantity)
      end
    end

    def remove_from_source(from_card)
      real_price_change = -calculate_price(from_card.quantity, from_card.foil_quantity)
      proxy_price_change = -calculate_proxy_price(from_card)

      UpdateTotals.call(
        collection: @from_collection,
        changes: {
          quantity: -from_card.quantity, foil_quantity: -from_card.foil_quantity,
          proxy_quantity: -from_card.proxy_quantity, proxy_foil_quantity: -from_card.proxy_foil_quantity,
          real_price: real_price_change, proxy_price: proxy_price_change
        }
      )
      from_card.destroy!
    end

    def decrease_source_quantity(from_card, new_quantity, new_foil_quantity, new_proxy_quantity,
                                 new_proxy_foil_quantity)
      quantity_change = -@quantity
      foil_quantity_change = -@foil_quantity
      proxy_quantity_change = -@proxy_quantity
      proxy_foil_quantity_change = -@proxy_foil_quantity

      real_price_change = calculate_price_change(quantity_change, foil_quantity_change)
      proxy_price_change = calculate_proxy_price_change(proxy_quantity_change, proxy_foil_quantity_change)

      update_card_quantities(from_card, new_quantity, new_foil_quantity, new_proxy_quantity, new_proxy_foil_quantity)

      UpdateTotals.call(
        collection: @from_collection,
        changes: {
          quantity: quantity_change, foil_quantity: foil_quantity_change, proxy_quantity: proxy_quantity_change,
          proxy_foil_quantity: proxy_foil_quantity_change,
          real_price: real_price_change, proxy_price: proxy_price_change
        }
      )
    end

    def update_card_quantities(card, quantity, foil_quantity, proxy_quantity, proxy_foil_quantity)
      card.update!(quantity:, foil_quantity:, proxy_quantity:, proxy_foil_quantity:)
    end

    def update_destination_collection(card_uuid)
      to_card = find_or_initialize_destination_card(card_uuid)
      increment_destination_quantities(to_card)

      real_price_change = calculate_price_change(@quantity, @foil_quantity)
      proxy_price_change = calculate_proxy_price_change(@proxy_quantity, @proxy_foil_quantity)

      UpdateTotals.call(
        collection: @to_collection,
        changes: {
          quantity: @quantity, foil_quantity: @foil_quantity, proxy_quantity: @proxy_quantity,
          proxy_foil_quantity: @proxy_foil_quantity, real_price: real_price_change, proxy_price: proxy_price_change
        }
      )
    end

    def find_or_initialize_destination_card(card_uuid)
      CollectionMagicCard.find_or_initialize_by(
        collection: @to_collection, magic_card: @magic_card, card_uuid: card_uuid
      )
    end

    def increment_destination_quantities(card)
      card.quantity = (card.quantity || 0) + @quantity
      card.foil_quantity = (card.foil_quantity || 0) + @foil_quantity
      card.proxy_quantity = (card.proxy_quantity || 0) + @proxy_quantity
      card.proxy_foil_quantity = (card.proxy_foil_quantity || 0) + @proxy_foil_quantity
      card.save!
    end

    def success_response
      {
        success: true, card_id: @magic_card.id, name: @magic_card.name, from_collection: @from_collection.name,
        to_collection: @to_collection.name
      }
    end
  end
end
