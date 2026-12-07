# Storage is the single interface the rest of the app uses to put bytes somewhere.
#
# Each backend is an adapter that implements Storage::Adapter (#write, #read, #delete).
# Which adapter is used is chosen by the STORAGE_BACKEND environment variable; each
# adapter reads its own settings from the environment (see README).
module Storage
  class Error < StandardError; end
  class NotFoundError < Error; end
  class ConfigurationError < Error; end

  ADAPTERS = {
    "local" => "Storage::LocalAdapter",
    "database" => "Storage::DatabaseAdapter",
    "s3" => "Storage::S3Adapter",
    "ftp" => "Storage::FtpAdapter"
  }.freeze

  module_function

  # Name of the backend new blobs are written to.
  def default_backend
    ENV.fetch("STORAGE_BACKEND", "local")
  end

  # Builds the adapter for a backend name, configured from the environment.
  def for(name)
    class_name = ADAPTERS[name.to_s]
    raise ConfigurationError, "Unknown storage backend: #{name.inspect}" unless class_name

    class_name.constantize.from_env
  end

  def default
    self.for(default_backend)
  end

  # Reads a required setting, failing loudly when it is missing.
  def env!(key)
    value = ENV[key]
    raise ConfigurationError, "#{key} must be set" if value.blank?

    value
  end
end
