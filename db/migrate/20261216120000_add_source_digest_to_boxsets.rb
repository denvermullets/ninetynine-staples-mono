# Digest of the set's mtgjson `data` as of its last full ingest, so the weekly run can skip a set whose
# cards have not changed.
class AddSourceDigestToBoxsets < ActiveRecord::Migration[8.1]
  def change
    add_column :boxsets, :source_digest, :string
  end
end
