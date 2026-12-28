# One card on one tab of the ownership page: how many of the copies the deck needs that tab accounts for,
# and where they are. Like DeckComparison::Row, it answers what the grouping service and the comparison's
# card partials ask of a deck row.
module DeckOwnership
  Row = Data.define(:magic_card, :board_type, :needed, :quantity, :unit_price, :locations) do
    def value = unit_price.to_f * quantity

    # "6 of 10" when the tab has some of the copies but not all of them
    def quantity_label = quantity < needed ? "#{quantity} of #{needed}" : quantity.to_s
  end
end
