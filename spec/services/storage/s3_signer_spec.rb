require "rails_helper"

# Checked against the worked examples in the AWS docs:
# https://docs.aws.amazon.com/AmazonS3/latest/API/sig-v4-header-based-auth.html
RSpec.describe Storage::S3Signer do
  subject(:signer) do
    described_class.new(
      access_key_id: "AKIAIOSFODNN7EXAMPLE",
      secret_access_key: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
      region: "us-east-1"
    )
  end

  let(:time) { Time.utc(2013, 5, 24) }

  it "matches the AWS 'GET Object' example" do
    headers = signer.sign(
      method: "GET",
      uri: URI("https://examplebucket.s3.amazonaws.com/test.txt"),
      headers: { "Range" => "bytes=0-9" },
      time: time
    )

    expect(headers["authorization"]).to eq(
      "AWS4-HMAC-SHA256 Credential=AKIAIOSFODNN7EXAMPLE/20130524/us-east-1/s3/aws4_request, " \
      "SignedHeaders=host;range;x-amz-content-sha256;x-amz-date, " \
      "Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41"
    )
    expect(headers["x-amz-date"]).to eq("20130524T000000Z")
  end

  it "matches the AWS 'PUT Object' example, including an encoded key" do
    body = "Welcome to Amazon S3."
    headers = signer.sign(
      method: "PUT",
      uri: URI("https://examplebucket.s3.amazonaws.com/#{described_class.uri_encode('test$file.text')}"),
      headers: { "Date" => "Fri, 24 May 2013 00:00:00 GMT", "x-amz-storage-class" => "REDUCED_REDUNDANCY" },
      payload_sha256: Digest::SHA256.hexdigest(body),
      time: time
    )

    expect(headers["authorization"]).to end_with(
      "SignedHeaders=date;host;x-amz-content-sha256;x-amz-date;x-amz-storage-class, " \
      "Signature=98ad721746da40c64f1a55b78f14c238d841ea1380cd77a1b5971af0ece108bd"
    )
  end

  it "includes a non-default port in the host header" do
    headers = signer.sign(method: "GET", uri: URI("http://s3:9000/bucket/key"), time: time)
    expect(headers["host"]).to eq("s3:9000")
  end

  describe ".uri_encode" do
    it "keeps only unreserved characters and uses uppercase hex" do
      expect(described_class.uri_encode("a-b_c.d~e f/g$é")).to eq("a-b_c.d~e%20f%2Fg%24%C3%A9")
    end
  end
end
