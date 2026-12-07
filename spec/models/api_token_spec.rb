require "rails_helper"

RSpec.describe ApiToken do
  it "stores only a digest of the token" do
    record, plain = described_class.generate!(name: "client")
    expect(plain).to start_with("sd_")
    expect(record.token_digest).to eq(Digest::SHA256.hexdigest(plain))
    expect(described_class.column_names).not_to include("token")
  end

  it "authenticates a valid token and rejects anything else" do
    record, plain = described_class.generate!(name: "client")
    expect(described_class.authenticate(plain)).to eq(record)
    expect(described_class.authenticate("#{plain}x")).to be_nil
    expect(described_class.authenticate("")).to be_nil
  end
end
