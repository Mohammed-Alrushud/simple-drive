require "rails_helper"

RSpec.describe Storage::FtpAdapter do
  describe "with a fake FTP connection" do
    let(:ftp) { instance_double(Net::FTP, "binary=": true, close: nil) }
    let(:adapter) { described_class.new(host: "ftp.test", username: "u", password: "p", root: "/blobs") }

    before { allow(Net::FTP).to receive(:new).and_return(ftp) }

    it "creates the folders and uploads in binary mode" do
      allow(ftp).to receive(:mkdir)
      expect(ftp).to receive(:storbinary).with("STOR /blobs/ab/abcd", kind_of(StringIO), Integer)

      adapter.write("abcd", "data")
      expect(ftp).to have_received(:mkdir).with("/blobs")
      expect(ftp).to have_received(:mkdir).with("/blobs/ab")
    end

    it "maps a 550 reply on read to NotFoundError" do
      allow(ftp).to receive(:retrbinary).and_raise(Net::FTPPermError, "550 No such file")
      expect { adapter.read("abcd") }.to raise_error(Storage::NotFoundError)
    end

    it "treats a 550 reply on delete as already gone" do
      allow(ftp).to receive(:delete).and_raise(Net::FTPPermError, "550 No such file")
      expect(adapter.delete("abcd")).to be_nil
    end

    it "raises on other permission errors on delete" do
      allow(ftp).to receive(:delete).and_raise(Net::FTPPermError, "553 Permission denied")
      expect { adapter.delete("abcd") }.to raise_error(Storage::Error, /FTP delete failed/)
    end

    it "wraps connection errors" do
      allow(Net::FTP).to receive(:new).and_raise(Errno::ECONNREFUSED)
      expect { adapter.read("abcd") }.to raise_error(Storage::Error, /FTP failed/)
    end
  end

  # Runs against a real FTP server (pyftpdlib in docker compose).
  context "against a real server", if: ENV["FTP_INTEGRATION"].present? do
    let(:adapter) { described_class.from_env }

    it_behaves_like "a storage adapter"
  end
end
