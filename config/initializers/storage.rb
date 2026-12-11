# Fail at boot, not on the first request, when the storage settings are wrong:
# STORAGE_BACKEND names a backend that doesn't exist (a typo such as "S3" for
# "s3"), or a setting the chosen backend needs is missing (e.g. LOCAL_STORAGE_PATH).
# Building the adapter only reads the environment; it opens no connection.
Rails.application.config.after_initialize do
  unless Storage::ADAPTERS.key?(Storage.default_backend)
    raise Storage::ConfigurationError,
          "Unknown STORAGE_BACKEND #{Storage.default_backend.inspect}; use one of: #{Storage::ADAPTERS.keys.join(', ')}"
  end

  Storage.default
end
