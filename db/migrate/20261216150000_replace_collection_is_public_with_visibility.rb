# A collection is public (listed everywhere), unlisted (open to anyone with the link, listed nowhere)
# or private (its owner only). The boolean could only say public or private.
class ReplaceCollectionIsPublicWithVisibility < ActiveRecord::Migration[8.1]
  def up
    add_column :collections, :visibility, :string, default: 'public', null: false
    execute "UPDATE collections SET visibility = 'private' WHERE is_public = FALSE"
    remove_column :collections, :is_public
  end

  def down
    add_column :collections, :is_public, :boolean, default: true, null: false
    # unlisted had no equivalent: it goes back to private, the side that exposes nothing new
    execute "UPDATE collections SET is_public = FALSE WHERE visibility <> 'public'"
    remove_column :collections, :visibility
  end
end
