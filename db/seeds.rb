# db:prepare seeds a new production database, which must not get a known password.
return if Rails.env.production?

user = User.find_or_create_by!(email_address: "dev@example.com") { |u| u.password = "password" }

[
  [ "Bench Press", "weighted", "chest", %w[ triceps shoulders ], "barbell" ],
  [ "Overhead Press", "weighted", "shoulders", %w[ triceps ], "barbell" ],
  [ "Back Squat", "weighted", "quads", %w[ glutes ], "barbell" ],
  [ "Deadlift", "weighted", "hamstrings", %w[ glutes back ], "barbell" ],
  [ "Barbell Row", "weighted", "back", %w[ biceps ], "barbell" ],
  [ "Pull-up", "bodyweight", "back", %w[ biceps ], "pull-up bar" ],
  [ "Chin-up", "bodyweight", "back", %w[ biceps ], "pull-up bar" ],
  [ "Dip", "bodyweight", "chest", %w[ triceps shoulders ], "parallel bars" ],
  [ "Push-up", "bodyweight", "chest", %w[ triceps shoulders ], nil ],
  [ "Pistol Squat", "bodyweight", "quads", %w[ glutes ], nil ],
  [ "Muscle-up", "bodyweight", "back", %w[ chest triceps ], "pull-up bar" ],
  [ "L-sit", "hold", "abs", %w[ triceps ], "parallel bars" ],
  [ "Tuck Planche", "hold", "shoulders", %w[ chest abs ], "parallel bars" ],
  [ "Tuck Front Lever", "hold", "back", %w[ abs ], "pull-up bar" ],
  [ "Handstand", "hold", "shoulders", %w[ abs ], nil ]
].each do |name, tracking_type, primary_muscle, secondary_muscles, equipment|
  user.exercises.find_or_create_by!(name:) do |exercise|
    exercise.assign_attributes(tracking_type:, primary_muscle:, secondary_muscles:, equipment:)
  end
end
