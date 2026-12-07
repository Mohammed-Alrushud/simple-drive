module Storage
  # Stores blob bytes in the blob_contents table, separate from the blobs
  # metadata table.
  class DatabaseAdapter < Adapter
    def self.from_env
      new
    end

    def write(key, data)
      BlobContent.create!(storage_key: key, data: data)
    rescue ActiveRecord::ActiveRecordError => e
      raise Storage::Error, "Database write failed: #{e.message}"
    end

    def read(key)
      content = BlobContent.find_by(storage_key: key)
      raise Storage::NotFoundError, "Blob data not found" unless content

      content.data
    end

    def delete(key)
      BlobContent.where(storage_key: key).delete_all
    end
  end
end
