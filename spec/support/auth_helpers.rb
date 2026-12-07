module AuthHelpers
  def auth_headers(token = api_token)
    { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
  end

  def api_token
    @api_token ||= ApiToken.generate!(name: "spec").last
  end
end

RSpec.configure do |config|
  config.include AuthHelpers, type: :request
end
