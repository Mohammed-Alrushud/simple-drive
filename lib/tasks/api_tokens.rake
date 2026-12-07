namespace :api_tokens do
  desc "Create an API token and print it once. Usage: bin/rails \"api_tokens:create[my-client]\""
  task :create, [:name] => :environment do |_t, args|
    _record, plain = ApiToken.generate!(name: args[:name].presence || "default")
    puts plain
  end
end
