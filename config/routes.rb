Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :v1 do
    post "blobs", to: "blobs#create"
    # *id lets ids contain slashes ("folder/file.txt"); format: false keeps
    # ".txt" as part of the id instead of a response format.
    get "blobs/*id", to: "blobs#show", format: false, as: :blob
  end
end
