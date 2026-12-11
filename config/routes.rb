Rails.application.routes.draw do
  namespace :v1 do
    post "blobs", to: "blobs#create"
    # *id lets ids contain slashes ("folder/file.txt"); format: false keeps
    # ".txt" as part of the id instead of a response format.
    get "blobs/*id", to: "blobs#show", format: false
  end

  # Anything else (unknown paths, wrong methods) gets a JSON 404 after the token check.
  root "errors#not_found", via: :all
  match "*path", to: "errors#not_found", via: :all, format: false
end
