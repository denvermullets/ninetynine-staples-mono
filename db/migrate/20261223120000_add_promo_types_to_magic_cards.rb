# mtgjson's promoTypes for a printing ("surgefoil", "prerelease", ...). The API reads "surgefoil" from it to
# tell the game client how to draw a foil.
#
# Existing rows stay empty until their set is ingested whole. Unchanged sets are skipped, so run
# IngestSets.perform_later(force: true) once after this ships.
class AddPromoTypesToMagicCards < ActiveRecord::Migration[8.1]
  def change
    add_column :magic_cards, :promo_types, :string, array: true, default: [], null: false
  end
end
