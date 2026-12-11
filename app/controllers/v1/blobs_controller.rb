module V1
  class BlobsController < ApplicationController
    # POST /v1/blobs  { "id": "...", "data": "<base64>" }
    def create
      id = params[:id]
      unless id.is_a?(String) && id.present?
        hint = request.media_type == "application/json" ? "" : " (send a JSON body with Content-Type: application/json)"
        return render_error("id is required and must be a string#{hint}", :unprocessable_content)
      end
      return render_error("data is required", :unprocessable_content) if params[:data].nil?

      result = blob_store.save(identifier: id, base64_data: params[:data])
      render json: serialize(result.blob), status: :created
    rescue BlobStore::InvalidData, ActiveRecord::RecordInvalid => e
      render_error(e.message, :unprocessable_content)
    rescue BlobStore::AlreadyExists => e
      render_error(e.message, :conflict)
    end

    # GET /v1/blobs/<id>   (the id may contain slashes)
    def show
      result = blob_store.fetch(params[:id])
      render json: serialize(result.blob).merge(data: Base64.strict_encode64(result.data))
                                         .slice(:id, :data, :size, :created_at)
    rescue BlobStore::NotFound => e
      render_error(e.message, :not_found)
    rescue BlobStore::Corrupted => e
      Rails.logger.error("[blobs] #{params[:id].inspect}: #{e.message}")
      render_error("Blob data is unavailable", :internal_server_error)
    end

    private

    def blob_store
      BlobStore.new
    end

    def serialize(blob)
      {
        id: blob.identifier,
        size: blob.size.to_s, # a string, as in the spec's example response
        created_at: blob.created_at.utc.iso8601
      }
    end
  end
end
