class CreateBlobContents < ActiveRecord::Migration[8.1]
  def change
    create_table :blob_contents do |t|
      t.string :storage_key, null: false, limit: 64
      t.binary :data, null: false
      t.datetime :created_at, null: false, default: -> { "CURRENT_TIMESTAMP" }
    end

    add_index :blob_contents, :storage_key, unique: true
  end
end
