# For local setup: if API_TOKEN is set, make sure that token can call the API.
# In real use, create tokens with: bin/rails "api_tokens:create[client-name]"
if ENV["API_TOKEN"].present?
  ApiToken.ensure!(name: "local", plain: ENV["API_TOKEN"])
  puts "API_TOKEN is ready to use."
end
