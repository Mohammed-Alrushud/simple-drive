require "openssl"
require "digest"

module Storage
  # Signs HTTP requests with AWS Signature Version 4, by hand.
  #
  # https://docs.aws.amazon.com/AmazonS3/latest/API/sig-v4-header-based-auth.html
  #
  # The four steps:
  #   1. Canonical request: method, path, query, headers and body hash in a fixed format.
  #   2. String to sign: algorithm, timestamp, scope, and the hash of step 1.
  #   3. Signing key: an HMAC chain over date, region and service, seeded with the secret.
  #   4. Signature: HMAC of step 2 with the key from step 3, sent in the Authorization header.
  class S3Signer
    ALGORITHM = "AWS4-HMAC-SHA256".freeze
    EMPTY_BODY_SHA256 = Digest::SHA256.hexdigest("").freeze

    def initialize(access_key_id:, secret_access_key:, region:, service: "s3")
      @access_key_id = access_key_id
      @secret_access_key = secret_access_key
      @region = region
      @service = service
    end

    # Returns the headers to send: the given ones plus host, x-amz-date,
    # x-amz-content-sha256 and authorization.
    #
    # uri must already have its path percent-encoded (see S3Adapter#object_uri).
    def sign(method:, uri:, headers: {}, payload_sha256: EMPTY_BODY_SHA256, time: Time.now.utc)
      amz_date = time.utc.strftime("%Y%m%dT%H%M%SZ")
      date = time.utc.strftime("%Y%m%d")

      headers = headers.transform_keys { |k| k.to_s.downcase }.merge(
        "host" => host_header(uri),
        "x-amz-date" => amz_date,
        "x-amz-content-sha256" => payload_sha256
      )

      signed_headers = headers.keys.sort.join(";")
      canonical_request = [
        method.to_s.upcase,
        canonical_path(uri),
        canonical_query(uri),
        canonical_headers(headers),
        signed_headers,
        payload_sha256
      ].join("\n")

      scope = "#{date}/#{@region}/#{@service}/aws4_request"
      string_to_sign = [ALGORITHM, amz_date, scope, Digest::SHA256.hexdigest(canonical_request)].join("\n")
      signature = OpenSSL::HMAC.hexdigest("SHA256", signing_key(date), string_to_sign)

      headers.merge(
        "authorization" => "#{ALGORITHM} Credential=#{@access_key_id}/#{scope}, " \
                           "SignedHeaders=#{signed_headers}, Signature=#{signature}"
      )
    end

    # Percent-encodes a string the way AWS expects: every byte except
    # A-Z a-z 0-9 - _ . ~ becomes %XX (uppercase hex).
    def self.uri_encode(string)
      string.to_s.b.gsub(/[^A-Za-z0-9\-_.~]/n) { |c| format("%%%02X", c.ord) }
    end

    private

    def host_header(uri)
      uri.default_port == uri.port ? uri.host : "#{uri.host}:#{uri.port}"
    end

    def canonical_path(uri)
      uri.path.empty? ? "/" : uri.path
    end

    def canonical_query(uri)
      return "" if uri.query.nil? || uri.query.empty?

      URI.decode_www_form(uri.query)
         .map { |k, v| [self.class.uri_encode(k), self.class.uri_encode(v)] }
         .sort
         .map { |k, v| "#{k}=#{v}" }
         .join("&")
    end

    def canonical_headers(headers)
      headers.sort.map { |k, v| "#{k}:#{v.to_s.strip.gsub(/\s+/, ' ')}\n" }.join
    end

    def signing_key(date)
      k_date = hmac("AWS4#{@secret_access_key}", date)
      k_region = hmac(k_date, @region)
      k_service = hmac(k_region, @service)
      hmac(k_service, "aws4_request")
    end

    def hmac(key, data)
      OpenSSL::HMAC.digest("SHA256", key, data)
    end
  end
end
