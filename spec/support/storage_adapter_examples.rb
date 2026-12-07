# The behavior every storage backend must have. Each adapter spec runs these
# against a real instance (a temp folder, the test database, RustFS, an FTP server).
RSpec.shared_examples "a storage adapter" do
  let(:key) { Digest::SHA256.hexdigest("shared-example-#{SecureRandom.hex(8)}") }
  let(:binary) { (0..255).map(&:chr).join.b * 4 } # every byte value, 1 KB

  after { adapter.delete(key) }

  it "reads back exactly the bytes it wrote" do
    adapter.write(key, binary)
    expect(adapter.read(key)).to eq(binary)
    expect(adapter.read(key).encoding).to eq(Encoding::BINARY)
  end

  it "stores empty data" do
    adapter.write(key, "".b)
    expect(adapter.read(key)).to eq("".b)
  end

  it "raises NotFoundError for a key that was never written" do
    expect { adapter.read(key) }.to raise_error(Storage::NotFoundError)
  end

  it "deletes data, and deleting twice is harmless" do
    adapter.write(key, "bye")
    adapter.delete(key)
    expect { adapter.read(key) }.to raise_error(Storage::NotFoundError)
    expect { adapter.delete(key) }.not_to raise_error
  end
end
