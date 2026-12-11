# Saves and loads blobs: decodes the client's Base64, writes the bytes to a
# storage backend, and keeps the blobs metadata table in step.
class BlobStore
  class InvalidData < StandardError; end
  class AlreadyExists < StandardError; end
  class NotFound < StandardError; end
  class Corrupted < StandardError; end

  Result = Struct.new(:blob, :data, keyword_init: true)

  # storage: the backend new blobs are written to. Defaults to STORAGE_BACKEND,
  # looked up only when saving, so a wrong default never blocks reads.
  def initialize(storage: nil)
    @storage = storage
  end

  def save(identifier:, base64_data:)
    data = decode(base64_data)
    raise AlreadyExists, "A blob with this id already exists" if Blob.find_by_identifier(identifier)

    storage = default_storage
    blob = Blob.new(identifier: identifier, size: data.bytesize, backend: storage.backend_name,
                    checksum: Digest::SHA256.hexdigest(data))

    # The metadata row and the data write succeed or fail together: if the
    # backend raises, the transaction rolls back and no metadata is left behind.
    Blob.transaction do
      blob.save!
      storage.write(blob.storage_key, data)
    end

    Result.new(blob: blob, data: data)
  rescue ActiveRecord::RecordNotUnique
    raise AlreadyExists, "A blob with this id already exists"
  rescue ActiveRecord::RecordInvalid => e
    # Two requests for the same new id at once: the loser fails the uniqueness check.
    raise AlreadyExists, "A blob with this id already exists" if e.record.errors.of_kind?(:storage_key, :taken)

    raise
  end

  def fetch(identifier)
    blob = Blob.find_by_identifier(identifier)
    raise NotFound, "Blob not found" unless blob

    # Read from the backend the blob was saved to, which may not be today's default.
    storage = @storage&.backend_name == blob.backend ? @storage : Storage.for(blob.backend)
    data = storage.read(blob.storage_key)
    raise Corrupted, "Stored data does not match its checksum" unless Digest::SHA256.hexdigest(data) == blob.checksum

    Result.new(blob: blob, data: data)
  rescue Storage::NotFoundError
    raise Corrupted, "Blob metadata exists but its data is missing from storage"
  end

  private

  def default_storage
    @storage ||= Storage.default
  end

  def decode(base64_data)
    raise InvalidData, "data must be a Base64 string" unless base64_data.is_a?(String)

    Base64.strict_decode64(base64_data)
  rescue ArgumentError
    raise InvalidData, "data is not valid Base64"
  end
end
