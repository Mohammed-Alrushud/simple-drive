require "rails_helper"

RSpec.describe Storage do
  it "builds the adapter named by STORAGE_BACKEND" do
    stub_const("ENV", ENV.to_h.merge("STORAGE_BACKEND" => "database"))
    expect(described_class.default).to be_a(Storage::DatabaseAdapter)
  end

  it "rejects an unknown backend name" do
    expect { described_class.for("dropbox") }.to raise_error(Storage::ConfigurationError, /Unknown/)
  end

  it "gives every adapter a short backend name" do
    expect(Storage::S3Adapter.backend_name).to eq("s3")
    expect(Storage::FtpAdapter.backend_name).to eq("ftp")
  end
end
