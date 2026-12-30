require "io/console"

namespace :users do
  desc "Create a user, asking for the password: bin/rails 'users:create[you@example.com]'"
  task :create, %i[ email ] => :environment do |_, args|
    password = $stdin.getpass("Password: ")
    password_confirmation = $stdin.getpass("Repeat password: ")
    user = User.new(email_address: args.email, password:, password_confirmation:)

    abort user.errors.full_messages.to_sentence unless user.save
    StarterExercises.add_to(user)
    puts "Created #{user.email_address}"
  end

  desc "Add the starter exercises an existing user lacks: bin/rails 'users:add_starter_exercises[you@example.com]'"
  task :add_starter_exercises, %i[ email ] => :environment do |_, args|
    user = User.find_by(email_address: args.email) || abort("No user with that email address")
    puts "Added #{StarterExercises.add_to(user).size} exercises"
  end
end
