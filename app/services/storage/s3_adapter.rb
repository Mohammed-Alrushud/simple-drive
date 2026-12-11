require "net/http"
require "digest"

module Storage
  # Stores blobs in any S3-compatible service (AWS S3, MinIO, DigitalOcean Spaces, ...)
  # using only Net::HTTP and a hand-written Signature V4 signer. No S3 library.
  class S3Adapter < Adapter
    def self.from_env
      region = ENV.fetch("S3_REGION", "us-east-1")
      new(
        endpoint: ENV.fetch("S3_ENDPOINT", "https://s3.#{region}.amazonaws.com"),
        bucket: Storage.env!("S3_BUCKET"),
        region: region,
        access_key_id: Storage.env!("S3_ACCESS_KEY_ID"),
        secret_access_key: Storage.env!("S3_SECRET_ACCESS_KEY"),
        path_style: ActiveModel::Type::Boolean.new.cast(ENV.fetch("S3_FORCE_PATH_STYLE", "false"))
      )
    end

    def initialize(endpoint:, bucket:, region:, access_key_id:, secret_access_key:, path_style: false)
      @endpoint = URI(endpoint)
      @bucket = bucket
      @region = region
      @path_style = path_style
      @signer = S3Signer.new(access_key_id: access_key_id, secret_access_key: secret_access_key, region: region)
    end

    def write(key, data)
      response = perform(Net::HTTP::Put, key, body: data,
                                              headers: { "content-type" => "application/octet-stream" })
      ensure_success!(response, "PUT")
    end

    def read(key)
      response = perform(Net::HTTP::Get, key)
      raise Storage::NotFoundError, "Blob data not found" if response.code == "404"

      ensure_success!(response, "GET")
      response.body.to_s.b
    end

    def delete(key)
      response = perform(Net::HTTP::Delete, key)
      ensure_success!(response, "DELETE") unless response.code == "404"
    end

    # Creates the bucket (S3 CreateBucket). Succeeds if we already own it.
    def create_bucket!
      body = nil
      unless @region == "us-east-1" # AWS wants the region in the body everywhere else
        body = "<CreateBucketConfiguration xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\">" \
               "<LocationConstraint>#{@region}</LocationConstraint></CreateBucketConfiguration>"
      end
      response = send_request(Net::HTTP::Put, bucket_uri, body: body)
      return if response.code == "409" && response.body.to_s.include?("BucketAlreadyOwnedByYou")

      ensure_success!(response, "CreateBucket")
    end

    # Path-style:            https://endpoint/bucket/key   (MinIO, RustFS, most self-hosted)
    # Virtual-hosted-style:  https://bucket.endpoint/key   (AWS default)
    def object_uri(key)
      encoded_key = key.split("/").map { |part| S3Signer.uri_encode(part) }.join("/")
      uri = bucket_uri
      uri.path = "#{uri.path.chomp('/')}/#{encoded_key}"
      uri
    end

    def bucket_uri
      uri = @endpoint.dup
      if @path_style
        uri.path = "/#{S3Signer.uri_encode(@bucket)}"
      else
        uri.host = "#{@bucket}.#{@endpoint.host}"
        uri.path = "/"
      end
      uri
    end

    private

    def perform(request_class, key, body: nil, headers: {})
      send_request(request_class, object_uri(key), body: body, headers: headers)
    end

    def send_request(request_class, uri, body: nil, headers: {})
      payload_sha256 = Digest::SHA256.hexdigest(body || "")
      signed = @signer.sign(method: request_class::METHOD, uri: uri, headers: headers, payload_sha256: payload_sha256)

      request = request_class.new(uri)
      signed.each { |name, value| request[name] = value }
      request.body = body if body

      # Short timeouts and no automatic retry: a stuck S3 server must not hold
      # one of the few server threads for long. max_retries: 0 stops Net::HTTP
      # from silently repeating a timed-out GET or PUT, which doubled the wait.
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5,
                                          read_timeout: 10, write_timeout: 10, max_retries: 0) do |http|
        http.request(request)
      end
    rescue SocketError, SystemCallError, IOError, Timeout::Error, Net::HTTPBadResponse,
           OpenSSL::SSL::SSLError => e
      raise Storage::Error, "S3 connection failed: #{e.message}"
    end

    def ensure_success!(response, verb)
      return if response.is_a?(Net::HTTPSuccess)

      code = response.body.to_s[%r{<Code>(.*?)</Code>}, 1]
      raise Storage::Error, "S3 #{verb} failed: HTTP #{response.code}#{" #{code}" if code}"
    end
  end
end
