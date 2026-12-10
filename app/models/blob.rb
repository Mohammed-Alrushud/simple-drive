# Metadata about a stored blob. The bytes themselves live in a storage backend.
#
# identifier - the id the client chose (any string: a UUID, a path, ...)
# storage_key - a safe key derived from identifier, used by the backends
# backend - which backend holds the bytes ("local", "database", "s3", "ftp")
# size - size of the decoded data in bytes
# checksum - SHA-256 of the data, checked on every read
class Blob < ApplicationRecord
  MAX_IDENTIFIER_LENGTH = 1024

  validates :identifier, presence: true, length: { maximum: MAX_IDENTIFIER_LENGTH }
  # PostgreSQL text can't hold a NUL character, so reject it here as a 422
  # instead of failing inside the database.
  validates :identifier, format: { without: /\u0000/, message: "must not contain a NUL character" }
  validates :storage_key, presence: true, uniqueness: true
  validates :backend, :checksum, presence: true
  validates :size, numericality: { greater_than_or_equal_to: 0 }

  before_validation :assign_storage_key, if: -> { identifier.present? && storage_key.blank? }

  def self.find_by_identifier(identifier)
    find_by(storage_key: storage_key_for(identifier))
  end

  # Client ids can hold "/", "..", spaces or anything else, so backends never see
  # them. Hashing gives a fixed-length, filesystem- and URL-safe key instead.
  def self.storage_key_for(identifier)
    Digest::SHA256.hexdigest(identifier)
  end

  private

  def assign_storage_key
    self.storage_key = self.class.storage_key_for(identifier)
  end
end
