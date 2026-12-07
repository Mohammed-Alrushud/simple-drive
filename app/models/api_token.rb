# A Bearer token that may call the API.
#
# Only a SHA-256 digest of the token is stored, so a leaked database does not
# leak working tokens. The plain token is shown once, when it is created.
class ApiToken < ApplicationRecord
  PREFIX = "sd_".freeze

  validates :name, presence: true
  validates :token_digest, presence: true, uniqueness: true

  # Creates a token and returns [record, plain_token].
  def self.generate!(name:)
    plain = "#{PREFIX}#{SecureRandom.base58(40)}"
    [create!(name: name, token_digest: digest(plain)), plain]
  end

  # Stores a token chosen by an operator (used for local setup via API_TOKEN).
  def self.ensure!(name:, plain:)
    find_or_create_by!(token_digest: digest(plain)) { |t| t.name = name }
  end

  def self.authenticate(plain)
    return nil if plain.blank?

    find_by(token_digest: digest(plain))
  end

  def self.digest(plain)
    Digest::SHA256.hexdigest(plain)
  end
end
