namespace :s3 do
  desc "Create the S3 bucket named by S3_BUCKET (does nothing if it already exists)"
  task create_bucket: :environment do
    Storage::S3Adapter.from_env.create_bucket!
    puts "Bucket #{ENV['S3_BUCKET']} is ready."
  end
end
