class ApplicationController < ActionController::API
  before_action :authenticate!

  rescue_from Storage::Error do |e|
    Rails.logger.error("[storage] #{e.class}: #{e.message}")
    render_error("Storage backend error", :bad_gateway)
  end

  # A missing or wrong setting is our fault, not the storage service's.
  rescue_from Storage::ConfigurationError do |e|
    Rails.logger.error("[storage] #{e.class}: #{e.message}")
    render_error("Storage is not configured correctly", :internal_server_error)
  end

  rescue_from ActionDispatch::Http::Parameters::ParseError do
    render_error("Request body is not valid JSON", :bad_request)
  end

  rescue_from ActionController::BadRequest do
    render_error("Bad request", :bad_request)
  end

  private

  attr_reader :current_api_token

  # Expects "Authorization: Bearer <token>".
  def authenticate!
    scheme, token = request.authorization.to_s.split(" ", 2)
    @current_api_token = ApiToken.authenticate(token.to_s.strip) if scheme&.casecmp?("Bearer")
    return if current_api_token

    response.headers["WWW-Authenticate"] = 'Bearer realm="simple-drive"'
    render_error("Missing or invalid Bearer token", :unauthorized)
  end

  def render_error(message, status)
    render json: { error: message }, status: status
  end
end
