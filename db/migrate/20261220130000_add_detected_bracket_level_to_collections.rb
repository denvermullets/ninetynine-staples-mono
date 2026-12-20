class AddDetectedBracketLevelToCollections < ActiveRecord::Migration[8.1]
  def change
    add_column :collections, :detected_bracket_level, :integer
  end
end
