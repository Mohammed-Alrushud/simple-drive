# Blob bytes for the "database" storage backend. Kept apart from the blobs
# metadata table on purpose: this table is just one more place to store data.
class BlobContent < ApplicationRecord
  validates :storage_key, presence: true, uniqueness: true
end
