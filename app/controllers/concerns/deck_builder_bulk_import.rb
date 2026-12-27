module DeckBuilderBulkImport
  extend ActiveSupport::Concern

  def bulk_import
    render @deck.digital_deck? ? 'deck_builder/import_decklist' : 'deck_builder/bulk_import'
  end

  # the whole list at once, digital decks only; back to the deck unless some lines need fixing
  def import_decklist
    result = DeckBuilder::ImportDecklist.call(deck: @deck, text: params[:decklist])
    return render_error_toast(result[:error]) unless result[:success]

    return redirect_to(deck_builder_path(@deck), status: :see_other) if result[:unmatched].empty?

    added = "Added #{helpers.pluralize(result[:added], 'card')}"
    render turbo_stream: turbo_stream.update('decklist_import', partial: 'deck_builder/decklist_import', locals: {
                                               deck: @deck, added: added, unmatched: result[:unmatched]
                                             })
  end

  def bulk_import_search
    results = DeckBuilder::Search.call(
      query: params[:name], user: current_user, deck: @deck, scope: 'all', limit: 20
    ).results

    exact = results.select { |r| r[:card].name.downcase == params[:name].to_s.downcase }
    results = exact.presence || results

    quantity = (params[:quantity] || 1).to_i
    render partial: 'deck_builder/bulk_import_card', locals: { results: results, deck: @deck, quantity: quantity }
  end
end
