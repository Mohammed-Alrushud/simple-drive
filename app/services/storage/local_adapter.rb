require "fileutils"
require "securerandom"

module Storage
  # Stores each blob as a file under a root directory.
  #
  # Files are spread across two levels of subfolders taken from the key
  # (ab/cd/abcd...), so no single folder grows too large.
  class LocalAdapter < Adapter
    KEY_FORMAT = /\A[A-Za-z0-9_-]+\z/

    def self.from_env
      new(root: Storage.env!("LOCAL_STORAGE_PATH"))
    end

    attr_reader :root

    def initialize(root:)
      @root = Pathname.new(root).expand_path
    end

    def write(key, data)
      path = path_for(key)
      FileUtils.mkdir_p(path.dirname)

      # Write to a temp file and rename it, so a reader never sees half a file.
      tmp = path.dirname.join(".#{path.basename}.#{SecureRandom.hex(4)}.tmp")
      File.binwrite(tmp, data)
      File.rename(tmp, path)
    rescue SystemCallError => e
      FileUtils.rm_f(tmp) if tmp
      raise Storage::Error, "Local write failed: #{e.message}"
    end

    def read(key)
      File.binread(path_for(key))
    rescue Errno::ENOENT
      raise Storage::NotFoundError, "Blob data not found"
    rescue SystemCallError => e
      raise Storage::Error, "Local read failed: #{e.message}"
    end

    def delete(key)
      FileUtils.rm_f(path_for(key))
    end

    private

    def path_for(key)
      raise ArgumentError, "Invalid storage key" unless KEY_FORMAT.match?(key) && key.length >= 4

      root.join(key[0, 2], key[2, 2], key)
    end
  end
end
