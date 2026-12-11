require "rails_helper"

RSpec.describe "V1 Blobs API" do
  let(:storage_dir) { Dir.mktmpdir("simple-drive-requests") }
  let(:data) { "SGVsbG8gU2ltcGxlIFN0b3JhZ2UgV29ybGQh" } # "Hello Simple Storage World!"

  around do |example|
    original = ENV.to_h.slice("STORAGE_BACKEND", "LOCAL_STORAGE_PATH")
    ENV["STORAGE_BACKEND"] = "local"
    ENV["LOCAL_STORAGE_PATH"] = storage_dir
    example.run
  ensure
    %w[STORAGE_BACKEND LOCAL_STORAGE_PATH].each { |k| ENV[k] = original[k] }
    FileUtils.rm_rf(storage_dir)
  end

  def post_blob(id:, data:, headers: auth_headers)
    post "/v1/blobs", params: { id: id, data: data }.to_json, headers: headers
  end

  def json = response.parsed_body

  describe "authentication" do
    it "rejects requests without a token" do
      post_blob(id: "a", data: data, headers: { "Content-Type" => "application/json" })
      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["WWW-Authenticate"]).to start_with("Bearer")
    end

    it "rejects an unknown token" do
      get "/v1/blobs/a", headers: auth_headers("sd_wrong")
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects a non-Bearer scheme" do
      get "/v1/blobs/a", headers: { "Authorization" => "Basic #{api_token}" }
      expect(response).to have_http_status(:unauthorized)
    end

    it "checks the token before answering unknown paths" do
      get "/rails/info/routes"
      expect(response).to have_http_status(:unauthorized)

      delete "/v1/blobs/a"
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "unknown paths and bad requests" do
    it "returns a JSON 404 for unknown paths and methods" do
      ["/", "/up", "/v2/blobs/a"].each do |path|
        get path, headers: auth_headers
        expect(response).to have_http_status(:not_found)
        expect(json).to eq("error" => "Not found")
      end

      delete "/v1/blobs/a", headers: auth_headers
      expect(response).to have_http_status(:not_found)
    end

    it "returns a JSON 400 for a body that is not valid JSON" do
      post "/v1/blobs", params: "{bad", headers: auth_headers
      expect(response).to have_http_status(:bad_request)
      expect(json).to eq("error" => "Request body is not valid JSON")
    end

    it "hints at the content type when the body was not sent as JSON" do
      post "/v1/blobs", params: { id: "a", data: data }.to_json,
                        headers: auth_headers.merge("Content-Type" => "text/plain")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to include("Content-Type: application/json")
    end
  end

  describe "POST /v1/blobs" do
    it "stores the blob and returns its metadata" do
      post_blob(id: "any_valid_string_or_identifier", data: data)

      expect(response).to have_http_status(:created)
      expect(json).to include("id" => "any_valid_string_or_identifier", "size" => "27")
      expect(Time.iso8601(json["created_at"])).to be_within(5.seconds).of(Time.current)
    end

    it "rejects data that is not valid Base64" do
      post_blob(id: "bad", data: "%%%not-base64%%%")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to match(/Base64/)
      expect(Blob.count).to eq(0)
    end

    it "requires id and data" do
      post_blob(id: nil, data: data)
      expect(response).to have_http_status(:unprocessable_content)

      post_blob(id: "x", data: nil)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects an id that is not a string" do
      post_blob(id: 123, data: data)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "accepts ids up to 1024 characters" do
      post_blob(id: "a" * 1024, data: data)
      expect(response).to have_http_status(:created)

      post_blob(id: "b" * 1025, data: data)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 500 without storing anything when STORAGE_BACKEND is not a known backend" do
      ENV["STORAGE_BACKEND"] = "S3"
      post_blob(id: "x", data: data)
      expect(response).to have_http_status(:internal_server_error)
      expect(json["error"]).to eq("Storage is not configured correctly")
      expect(Blob.count).to eq(0)
    end

    it "rejects an id containing a NUL character" do
      post_blob(id: "a\u0000b", data: data)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to match(/NUL/)
    end

    it "returns 409 when the id is taken" do
      post_blob(id: "dup", data: data)
      post_blob(id: "dup", data: data)
      expect(response).to have_http_status(:conflict)
    end

    it "returns 502 and stores nothing when the backend fails" do
      allow_any_instance_of(Storage::LocalAdapter).to receive(:write).and_raise(Storage::Error, "boom")
      post_blob(id: "x", data: data)
      expect(response).to have_http_status(:bad_gateway)
      expect(Blob.count).to eq(0)
    end
  end

  describe "GET /v1/blobs/:id" do
    it "returns the blob in the documented shape" do
      post_blob(id: "any_valid_string_or_identifier", data: data)
      get "/v1/blobs/any_valid_string_or_identifier", headers: auth_headers

      expect(response).to have_http_status(:ok)
      expect(json.keys).to eq(%w[id data size created_at])
      expect(json).to include("id" => "any_valid_string_or_identifier", "data" => data, "size" => "27")
      expect(json["created_at"]).to match(/\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z/)
    end

    it "works with ids that look like paths, contain dots, or need URL encoding" do
      ["folder/sub/file.txt", "report.v2.pdf", "spaces and ünïcode"].each do |id|
        post_blob(id: id, data: data)
        get "/v1/blobs/#{id.split('/').map { |s| ERB::Util.url_encode(s) }.join('/')}", headers: auth_headers
        expect(json["id"]).to eq(id)
      end
    end

    it "finds ids with a leading, trailing or double slash when those slashes are sent as %2F" do
      ["/home/john/a.txt", "dir/", "a//b"].each do |id|
        post_blob(id: id, data: data)
        get "/v1/blobs/#{ERB::Util.url_encode(id)}", headers: auth_headers
        expect(response).to have_http_status(:ok)
        expect(json["id"]).to eq(id)
      end
    end

    it "round-trips arbitrary binary data" do
      bytes = Random.new(42).bytes(5_000)
      post_blob(id: "bin", data: Base64.strict_encode64(bytes))
      get "/v1/blobs/bin", headers: auth_headers
      expect(Base64.strict_decode64(json["data"])).to eq(bytes)
      expect(json["size"]).to eq("5000")
    end

    it "still reads existing blobs when STORAGE_BACKEND is wrong" do
      post_blob(id: "kept", data: data)
      ENV["STORAGE_BACKEND"] = "S3"

      get "/v1/blobs/kept", headers: auth_headers
      expect(response).to have_http_status(:ok)
      expect(json["data"]).to eq(data)
    end

    it "returns 404 for an unknown id" do
      get "/v1/blobs/missing", headers: auth_headers
      expect(response).to have_http_status(:not_found)
    end

    it "returns 500 when the metadata exists but the data is gone" do
      post_blob(id: "lost", data: data)
      FileUtils.rm_rf(Dir.glob(File.join(storage_dir, "*")))

      get "/v1/blobs/lost", headers: auth_headers
      expect(response).to have_http_status(:internal_server_error)
      expect(json["error"]).to eq("Blob data is unavailable")
    end

    it "returns 502 when the backend fails" do
      post_blob(id: "x", data: data)
      allow_any_instance_of(Storage::LocalAdapter).to receive(:read).and_raise(Storage::Error, "boom")

      get "/v1/blobs/x", headers: auth_headers
      expect(response).to have_http_status(:bad_gateway)
    end
  end
end
