class CreateCommanderBuildWants < ActiveRecord::Migration[8.1]
  def change
    create_table :commander_build_wants do |t|
      t.references :user, null: false, foreign_key: true
      t.uuid :scryfall_oracle_id, null: false
      t.timestamps
    end

    add_index :commander_build_wants, %i[user_id scryfall_oracle_id], unique: true
  end
end
