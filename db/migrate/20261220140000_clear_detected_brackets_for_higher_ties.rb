# Detection now picks the higher of two brackets with the same limits, so levels saved before that are out of
# date. Cleared ones are worked out again the next time they're needed.
class ClearDetectedBracketsForHigherTies < ActiveRecord::Migration[8.1]
  class Collection < ActiveRecord::Base
    self.table_name = 'collections'
    self.inheritance_column = nil
  end

  def up
    Collection.where.not(detected_bracket_level: nil).update_all(detected_bracket_level: nil)
  end

  def down; end
end
