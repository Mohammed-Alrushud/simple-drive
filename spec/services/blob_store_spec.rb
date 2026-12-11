require "rails_helper"

RSpec.describe BlobStore do
  let(:storage) { Storage::DatabaseAdapter.new }
  let(:store) { described_class.new(storage: storage) }
  let(:encoded) { Base64.strict_encode64("Hello Simple Storage World!") }

  describe "#save" do
    it "writes the bytes to storage and the metadata to blobs" do
      result = store.save(identifier: "greeting", base64_data: encoded)

      expect(result.blob).to have_attributes(identifier: "greeting", size: 27, backend: "database")
      expect(storage.read(result.blob.storage_key)).to eq("Hello Simple Storage World!")
    end

    it "rejects data that is not Base64" do
      expect { store.save(identifier: "x", base64_data: "not base64!!") }.to raise_error(BlobStore::InvalidData)
      expect(Blob.count).to eq(0)
    end

    it "rejects a duplicate id" do
      store.save(identifier: "dup", base64_data: encoded)
      expect { store.save(identifier: "dup", base64_data: encoded) }.to raise_error(BlobStore::AlreadyExists)
    end

    it "reports a duplicate when another request saves the same id first" do
      store.save(identifier: "race", base64_data: encoded)
      # Simulate losing the race: the existence check ran before the other save committed.
      allow(Blob).to receive(:find_by_identifier).and_return(nil)

      expect { store.save(identifier: "race", base64_data: encoded) }.to raise_error(BlobStore::AlreadyExists)
    end

    it "leaves no metadata behind when the backend fails" do
      allow(storage).to receive(:write).and_raise(Storage::Error, "disk full")
      expect { store.save(identifier: "x", base64_data: encoded) }.to raise_error(Storage::Error)
      expect(Blob.count).to eq(0)
    end
  end

  describe "#fetch" do
    it "returns the blob and its bytes" do
      store.save(identifier: "a/b/c.txt", base64_data: encoded)
      result = store.fetch("a/b/c.txt")
      expect(result.data).to eq("Hello Simple Storage World!")
    end

    it "raises NotFound for an unknown id" do
      expect { store.fetch("nope") }.to raise_error(BlobStore::NotFound)
    end

    it "reads from the backend the blob was saved to, even after the default changes" do
      Dir.mktmpdir do |dir|
        local = Storage::LocalAdapter.new(root: dir)
        described_class.new(storage: local).save(identifier: "old", base64_data: encoded)
        allow(Storage).to receive(:for).with("local").and_return(local)

        expect(store.fetch("old").data).to eq("Hello Simple Storage World!")
      end
    end

    it "raises Corrupted when the stored bytes were changed" do
      blob = store.save(identifier: "x", base64_data: encoded).blob
      BlobContent.find_by(storage_key: blob.storage_key).update!(data: "tampered")
      expect { store.fetch("x") }.to raise_error(BlobStore::Corrupted, /checksum/)
    end

    it "raises Corrupted when the data is missing from storage" do
      blob = store.save(identifier: "x", base64_data: encoded).blob
      storage.delete(blob.storage_key)
      expect { store.fetch("x") }.to raise_error(BlobStore::Corrupted, /missing/)
    end
  end
end
