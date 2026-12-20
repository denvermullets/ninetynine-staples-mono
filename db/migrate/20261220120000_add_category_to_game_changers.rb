class AddCategoryToGameChangers < ActiveRecord::Migration[8.1]
  def change
    add_column :game_changers, :category, :string
  end
end
