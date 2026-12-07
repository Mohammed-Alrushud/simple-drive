module Storage
  # The contract every storage backend implements.
  #
  # Keys are opaque, filesystem-safe strings chosen by the app (see Blob#storage_key),
  # never the raw id sent by the client. Data is always a binary String.
  class Adapter
    # Builds an instance from environment variables.
    def self.from_env
      raise NotImplementedError, "#{name}.from_env is not implemented"
    end

    # Short name stored with each blob so it can be read back later,
    # even after the default backend changes.
    def self.backend_name
      Storage::ADAPTERS.key(name)
    end

    def backend_name
      self.class.backend_name
    end

    # Stores data under key. Raises Storage::Error on failure.
    def write(key, data)
      raise NotImplementedError
    end

    # Returns the data stored under key. Raises Storage::NotFoundError if missing.
    def read(key)
      raise NotImplementedError
    end

    # Removes the data stored under key. Does nothing if it is missing.
    def delete(key)
      raise NotImplementedError
    end
  end
end
