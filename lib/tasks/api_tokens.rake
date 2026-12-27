namespace :api_tokens do
  desc "Create an API token: bin/rails 'api_tokens:create[you@example.com,Claude,agent]' (presets: full, agent)"
  task :create, %i[ email name preset ] => :environment do |_, args|
    scopes = ApiToken::PRESETS.fetch(args.preset) { abort "Preset must be one of: #{ApiToken::PRESETS.keys.join(", ")}" }
    user = User.find_by(email_address: args.email) || abort("No user with that email address")
    token = user.api_tokens.create!(name: args.name, scopes:)

    puts "Token for #{token.name}, shown only once:", token.plaintext
  end
end
