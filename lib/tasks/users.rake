require "io/console"

namespace :users do
  desc "Create a user, asking for the password: bin/rails 'users:create[you@example.com]'"
  task :create, %i[ email ] => :environment do |_, args|
    password = $stdin.getpass("Password: ")
    password_confirmation = $stdin.getpass("Repeat password: ")
    user = User.new(email_address: args.email, password:, password_confirmation:)

    abort user.errors.full_messages.to_sentence unless user.save
    puts "Created #{user.email_address}"
  end
end
