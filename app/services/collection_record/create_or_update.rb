# this service will create or update a collection record and update the collection totals.
#
# The quantities are the record's new totals, unless `add: true`, when they are copies to put on top of
# whatever the collection already holds - read here, inside the transaction, not from the form.
#
# A successful result also carries `wants_filled`: the owner's want list rows these new copies have
# just filled, so the caller can offer to take them off the list.
module CollectionRecord
  class CreateOrUpdate < Service
    include PriceCalculator

    def initialize(params:, add: false)
      @add = add
      @collection = Collection.find(params[:collection_id])
      @magic_card = MagicCard.find(params[:magic_card_id])
      @quantity = [params[:quantity].to_i, 0].max
      @foil_quantity = [params[:foil_quantity].to_i, 0].max
      @proxy_quantity = [params[:proxy_quantity].to_i, 0].max
      @proxy_foil_quantity = [params[:proxy_foil_quantity].to_i, 0].max
      @card_uuid = params[:card_uuid]
    end

    def call
      return { action: :nothing_added, name: @magic_card.name, wants_filled: [] } if @add && all_zero?

      ActiveRecord::Base.transaction do
        collection_card = CollectionMagicCard.find_or_initialize_by(
          collection: @collection,
          magic_card: @magic_card,
          card_uuid: @card_uuid
        )
        add_existing_quantities(collection_card) if @add

        if all_zero?
          delete_collection_card(collection_card)

          return { action: :delete, name: collection_card.magic_card.name, wants_filled: [] }
        else
          wants_filled = update_collection_card(collection_card)

          return { action: :success, name: collection_card.magic_card.name, wants_filled: }
        end
      end
    end

    private

    def all_zero?
      [@quantity, @foil_quantity, @proxy_quantity, @proxy_foil_quantity].all?(&:zero?)
    end

    def add_existing_quantities(collection_card)
      @quantity += collection_card.quantity.to_i
      @foil_quantity += collection_card.foil_quantity.to_i
      @proxy_quantity += collection_card.proxy_quantity.to_i
      @proxy_foil_quantity += collection_card.proxy_foil_quantity.to_i
    end

    def delete_collection_card(collection_card)
      return unless collection_card.persisted?

      real_price = calculate_real_price(collection_card)
      proxy_price = calculate_proxy_price(collection_card)

      UpdateTotals.call(
        collection: @collection,
        changes: {
          quantity: -collection_card.quantity,
          foil_quantity: -collection_card.foil_quantity,
          proxy_quantity: -collection_card.proxy_quantity,
          proxy_foil_quantity: -collection_card.proxy_foil_quantity,
          real_price: -real_price,
          proxy_price: -proxy_price
        }
      )
      collection_card.destroy!
    end

    def update_collection_card(collection_card)
      quantity_change = @quantity - collection_card.quantity
      foil_quantity_change = @foil_quantity - collection_card.foil_quantity
      proxy_quantity_change = @proxy_quantity - collection_card.proxy_quantity
      proxy_foil_quantity_change = @proxy_foil_quantity - collection_card.proxy_foil_quantity

      real_price_change = calculate_price_change(quantity_change, foil_quantity_change)
      proxy_price_change = calculate_proxy_price_change(proxy_quantity_change, proxy_foil_quantity_change)

      update_card_quantities(collection_card)
      @collection.update!(cover_card_id: @magic_card.id) if @collection.cover_card_id.nil?

      UpdateTotals.call(
        collection: @collection,
        changes: {
          quantity: quantity_change,
          foil_quantity: foil_quantity_change,
          proxy_quantity: proxy_quantity_change,
          proxy_foil_quantity: proxy_foil_quantity_change,
          real_price: real_price_change,
          proxy_price: proxy_price_change
        }
      )

      wants_filled(collection_card, quantity_change, foil_quantity_change)
    end

    # staged and needed rows are cards the user does not hold yet, so they fill nothing
    def wants_filled(collection_card, quantity_change, foil_quantity_change)
      return [] if collection_card.staged? || collection_card.needed?

      WantList::Filled.call(
        user: @collection.user,
        additions: { @magic_card => { quantity: quantity_change, foil_quantity: foil_quantity_change } }
      )
    end

    def update_card_quantities(card)
      card.update!(
        quantity: @quantity,
        foil_quantity: @foil_quantity,
        proxy_quantity: @proxy_quantity,
        proxy_foil_quantity: @proxy_foil_quantity
      )
    end
  end
end
