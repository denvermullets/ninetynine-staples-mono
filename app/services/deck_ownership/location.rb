# Some copies of one card in one collection or deck.
module DeckOwnership
  Location = Data.define(:collection_id, :name, :quantity, :proxies) do
    # "2 in Binder", "1 in Binder (proxy)", "3 in Binder (1 proxy)"
    def label
      "#{quantity} in #{name}#{proxy_note}"
    end

    private

    def proxy_note
      return if proxies.zero?

      proxies == quantity ? ' (proxy)' : " (#{proxies} proxy)"
    end
  end
end
