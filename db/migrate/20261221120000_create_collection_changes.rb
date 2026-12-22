class CreateCollectionChanges < ActiveRecord::Migration[8.1]
  def change
    create_table :collection_changes do |t|
      t.references :collection, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.uuid :batch_id, null: false
      t.string :action, null: false
      t.string :reason
      t.references :magic_card, foreign_key: { on_delete: :nullify }
      t.string :card_name
      t.references :related_collection, foreign_key: { to_table: :collections, on_delete: :nullify }
      t.string :related_name
      t.jsonb :details, null: false, default: {}
      t.datetime :created_at, null: false
      t.index %i[collection_id batch_id id]
    end
  end
end
