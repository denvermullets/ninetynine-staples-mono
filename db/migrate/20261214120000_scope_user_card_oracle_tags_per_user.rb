# User tags are private to whoever added them, so two users may each put the same tag on the same card.
# Scryfall rows stay one per (tag, card); the importer upserts against that index by name.
class ScopeUserCardOracleTagsPerUser < ActiveRecord::Migration[8.1]
  def change
    remove_index :card_oracle_tags, %i[oracle_tag_id scryfall_oracle_id source],
                 unique: true, name: 'idx_card_oracle_tags_unique'

    add_index :card_oracle_tags, %i[oracle_tag_id scryfall_oracle_id],
              unique: true, where: "source = 'scryfall'", name: 'idx_card_oracle_tags_scryfall_unique'
    add_index :card_oracle_tags, %i[oracle_tag_id scryfall_oracle_id user_id],
              unique: true, where: "source = 'user'", name: 'idx_card_oracle_tags_user_unique'
  end
end
