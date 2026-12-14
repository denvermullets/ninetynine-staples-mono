# Which tokens (and emblems) a card makes, from mtgjson: a token's relatedCards.reverseRelated names the
# cards that make it, and a card's relatedCards.tokens lists token uuids. A row ties a card name - every
# printing of the card, whatever set it came from - to one token printing.
class CreateCardTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :card_tokens do |t|
      t.string :card_name, null: false
      t.references :token, null: false, foreign_key: { to_table: :magic_cards, on_delete: :cascade }, index: false
      t.timestamps
    end

    add_index :card_tokens, %i[token_id card_name], unique: true
    add_index :card_tokens, 'lower(card_name)', name: 'index_card_tokens_on_lower_card_name'
  end
end
