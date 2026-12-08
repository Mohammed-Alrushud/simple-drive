require "rails_helper"

RSpec.describe Storage::S3Adapter do
  let(:settings) do
    {
      endpoint: "http://s3.test:9000",
      bucket: "bucket",
      region: "us-east-1",
      access_key_id: "AKID",
      secret_access_key: "SECRET",
      path_style: true
    }
  end
  let(:adapter) { described_class.new(**settings) }
  let(:url) { "http://s3.test:9000/bucket/abcd" }

  describe "requests (HTTP stubbed)" do
    it "PUTs the bytes with a SigV4 signature and the body hash" do
      stub = stub_request(:put, url).with(
        body: "hello",
        headers: {
          "Authorization" => %r{\AAWS4-HMAC-SHA256 Credential=AKID/\d{8}/us-east-1/s3/aws4_request, SignedHeaders=content-type;host;x-amz-content-sha256;x-amz-date, Signature=\h{64}\z},
          "X-Amz-Content-Sha256" => Digest::SHA256.hexdigest("hello")
        }
      ).to_return(status: 200)

      adapter.write("abcd", "hello")
      expect(stub).to have_been_requested
    end

    it "GETs the bytes back as binary" do
      stub_request(:get, url).to_return(status: 200, body: "\xFF\x00".b)
      expect(adapter.read("abcd")).to eq("\xFF\x00".b)
    end

    it "maps 404 to NotFoundError" do
      stub_request(:get, url).to_return(status: 404, body: "<Error><Code>NoSuchKey</Code></Error>")
      expect { adapter.read("abcd") }.to raise_error(Storage::NotFoundError)
    end

    it "reports the S3 error code on other failures" do
      stub_request(:put, url).to_return(status: 403, body: "<Error><Code>SignatureDoesNotMatch</Code></Error>")
      expect { adapter.write("abcd", "x") }.to raise_error(Storage::Error, /403 SignatureDoesNotMatch/)
    end

    it "wraps connection errors" do
      stub_request(:get, url).to_raise(Errno::ECONNREFUSED)
      expect { adapter.read("abcd") }.to raise_error(Storage::Error, /connection failed/)
    end
  end

  describe "#object_uri" do
    it "uses the bucket as the first path segment in path-style mode" do
      expect(adapter.object_uri("ab/c d").to_s).to eq("http://s3.test:9000/bucket/ab/c%20d")
    end

    it "uses the bucket as a subdomain in virtual-hosted mode" do
      adapter = described_class.new(**settings, endpoint: "https://s3.us-east-1.amazonaws.com", path_style: false)
      expect(adapter.object_uri("abcd").to_s).to eq("https://bucket.s3.us-east-1.amazonaws.com/abcd")
    end
  end

  # Runs against a real S3-compatible server (RustFS in docker compose).
  context "against a real server", if: ENV["S3_INTEGRATION"].present? do
    let(:adapter) { described_class.from_env }

    it_behaves_like "a storage adapter"
  end
end
