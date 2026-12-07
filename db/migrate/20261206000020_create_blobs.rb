class CreateBlobs < ActiveRecord::Migration[8.1]
  def change
    create_table :blobs do |t|
      t.string :identifier, null: false, limit: 1024
      t.string :storage_key, null: false, limit: 64
      t.string :backend, null: false, limit: 32
      t.bigint :size, null: false
      t.string :checksum, null: false, limit: 64
      t.timestamps
    end

    # storage_key is SHA-256(identifier): a short, fixed-length stand-in that is
    # unique exactly when identifier is, and small enough to index.
    add_index :blobs, :storage_key, unique: true
  end
end
