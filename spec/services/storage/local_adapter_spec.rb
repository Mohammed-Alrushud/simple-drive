require "rails_helper"

RSpec.describe Storage::LocalAdapter do
  let(:root) { Dir.mktmpdir("simple-drive-spec") }
  let(:adapter) { described_class.new(root: root) }

  after { FileUtils.rm_rf(root) }

  it_behaves_like "a storage adapter"

  it "spreads files into two levels of folders taken from the key" do
    key = "abcdef0123"
    adapter.write(key, "hi")
    expect(File.binread(File.join(root, "ab", "cd", key))).to eq("hi")
  end

  it "leaves no temp files behind" do
    adapter.write("abcdef0123", "hi")
    expect(Dir.glob(File.join(root, "**", "*.tmp"), File::FNM_DOTMATCH)).to be_empty
  end

  it "refuses keys that could escape the root folder" do
    expect { adapter.write("../../etc/passwd", "x") }.to raise_error(ArgumentError)
    expect { adapter.read("..%2F..") }.to raise_error(ArgumentError)
  end

  it "wraps filesystem errors in Storage::Error" do
    allow(File).to receive(:binwrite).and_raise(Errno::ENOSPC)
    expect { adapter.write("abcdef0123", "x") }.to raise_error(Storage::Error, /No space/)
  end

  describe ".from_env" do
    it "requires LOCAL_STORAGE_PATH" do
      stub_const("ENV", ENV.to_h.except("LOCAL_STORAGE_PATH"))
      expect { described_class.from_env }.to raise_error(Storage::ConfigurationError, /LOCAL_STORAGE_PATH/)
    end
  end
end
