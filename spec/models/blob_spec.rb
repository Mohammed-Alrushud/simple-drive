require "rails_helper"

RSpec.describe Blob do
  def build_blob(**attrs)
    described_class.new({ identifier: "a/b/c.txt", backend: "local", size: 3,
                          checksum: Digest::SHA256.hexdigest("abc") }.merge(attrs))
  end

  it "derives storage_key from the id as a SHA-256 hex digest" do
    blob = build_blob
    expect(blob).to be_valid
    expect(blob.storage_key).to eq(Digest::SHA256.hexdigest("a/b/c.txt"))
    expect(blob.storage_key).to match(/\A\h{64}\z/)
  end

  it "gives the same id the same key and different ids different keys" do
    expect(described_class.storage_key_for("x")).to eq(described_class.storage_key_for("x"))
    expect(described_class.storage_key_for("x")).not_to eq(described_class.storage_key_for("X"))
  end

  it "finds a blob by its id" do
    blob = build_blob.tap(&:save!)
    expect(described_class.find_by_identifier("a/b/c.txt")).to eq(blob)
    expect(described_class.find_by_identifier("a/b/c")).to be_nil
  end

  it "rejects a second blob with the same id" do
    build_blob.save!
    duplicate = build_blob
    expect(duplicate).not_to be_valid
    expect(duplicate.errors.of_kind?(:storage_key, :taken)).to be(true)
  end

  it "accepts ids up to 1024 characters" do
    expect(build_blob(identifier: "a" * 1024)).to be_valid
    expect(build_blob(identifier: "a" * 1025)).not_to be_valid
  end

  it "rejects a missing id and an id with a NUL character" do
    expect(build_blob(identifier: "")).not_to be_valid
    expect(build_blob(identifier: "a\u0000b")).not_to be_valid
  end

  it "requires backend and checksum and a size of zero or more" do
    expect(build_blob(backend: nil)).not_to be_valid
    expect(build_blob(checksum: nil)).not_to be_valid
    expect(build_blob(size: -1)).not_to be_valid
    expect(build_blob(size: 0)).to be_valid
  end
end
