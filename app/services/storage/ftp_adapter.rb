require "net/ftp"
require "stringio"

module Storage
  # Stores blobs on an FTP server, laid out like LocalAdapter (ab/key).
  class FtpAdapter < Adapter
    def self.from_env
      new(
        host: Storage.env!("FTP_HOST"),
        port: ENV.fetch("FTP_PORT", 21).to_i,
        username: Storage.env!("FTP_USER"),
        password: Storage.env!("FTP_PASSWORD"),
        root: ENV.fetch("FTP_ROOT", "/"),
        passive: ActiveModel::Type::Boolean.new.cast(ENV.fetch("FTP_PASSIVE", "true"))
      )
    end

    def initialize(host:, username:, password:, port: 21, root: "/", passive: true)
      @host = host
      @port = port
      @username = username
      @password = password
      @root = root.chomp("/")
      @passive = passive
    end

    def write(key, data)
      connect do |ftp|
        dir = dir_for(key)
        mkdir_p(ftp, dir)
        ftp.storbinary("STOR #{dir}/#{key}", StringIO.new(data), Net::FTP::DEFAULT_BLOCKSIZE)
      end
    rescue Net::FTPPermError => e
      raise Storage::Error, "FTP write failed: #{e.message.strip}"
    end

    def read(key)
      connect do |ftp|
        data = +""
        ftp.retrbinary("RETR #{dir_for(key)}/#{key}", Net::FTP::DEFAULT_BLOCKSIZE) { |chunk| data << chunk }
        data.b
      end
    rescue Net::FTPPermError => e
      raise Storage::NotFoundError, "Blob data not found" if e.message.start_with?("550")

      raise Storage::Error, "FTP read failed: #{e.message.strip}"
    end

    def delete(key)
      connect { |ftp| ftp.delete("#{dir_for(key)}/#{key}") }
    rescue Net::FTPPermError => e
      return nil if e.message.start_with?("550") # already gone

      raise Storage::Error, "FTP delete failed: #{e.message.strip}"
    end

    private

    def connect
      ftp = Net::FTP.new(@host, port: @port, username: @username, password: @password,
                                passive: @passive, open_timeout: 5, read_timeout: 10)
      ftp.binary = true
      yield ftp
    rescue Net::FTPError, SocketError, SystemCallError, IOError, Timeout::Error => e
      raise e if e.is_a?(Net::FTPPermError) # let callers map "550 not found"

      raise Storage::Error, "FTP failed: #{e.message.strip}"
    ensure
      ftp&.close
    end

    def dir_for(key)
      "#{@root}/#{key[0, 2]}"
    end

    # Creates each folder in path, ignoring "already exists" errors.
    def mkdir_p(ftp, path)
      path.split("/").reject(&:empty?).inject("") do |parent, part|
        current = "#{parent}/#{part}"
        begin
          ftp.mkdir(current)
        rescue Net::FTPPermError
          nil
        end
        current
      end
    end
  end
end
