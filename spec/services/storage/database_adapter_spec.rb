require "rails_helper"

RSpec.describe Storage::DatabaseAdapter do
  let(:adapter) { described_class.new }

  it_behaves_like "a storage adapter"

  it "keeps data in blob_contents, not in the blobs metadata table" do
    adapter.write("abcd1234", "payload")
    expect(BlobContent.find_by(storage_key: "abcd1234").data).to eq("payload")
    expect(Blob.count).to eq(0)
  end

  it "raises Storage::Error when the key is already taken" do
    adapter.write("abcd1234", "one")
    expect { adapter.write("abcd1234", "two") }.to raise_error(Storage::Error)
  end
end
