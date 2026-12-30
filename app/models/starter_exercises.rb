class StarterExercises
  # Columns: name, primary muscle, secondary muscles, equipment.
  LIST = {
    "weighted" => [
      [ "Bench Press", "chest", %w[ triceps shoulders ], "barbell" ],
      [ "Incline Bench Press", "chest", %w[ shoulders triceps ], "barbell" ],
      [ "Dumbbell Bench Press", "chest", %w[ triceps shoulders ], "dumbbells" ],
      [ "Overhead Press", "shoulders", %w[ triceps ], "barbell" ],
      [ "Lateral Raise", "shoulders", [], "dumbbells" ],
      [ "Face Pull", "shoulders", %w[ back ], "cable" ],
      [ "Barbell Row", "back", %w[ biceps ], "barbell" ],
      [ "Dumbbell Row", "back", %w[ biceps ], "dumbbells" ],
      [ "Lat Pulldown", "back", %w[ biceps ], "cable" ],
      [ "Seated Cable Row", "back", %w[ biceps ], "cable" ],
      [ "Back Squat", "quads", %w[ glutes ], "barbell" ],
      [ "Front Squat", "quads", %w[ glutes abs ], "barbell" ],
      [ "Leg Press", "quads", %w[ glutes ], "machine" ],
      [ "Bulgarian Split Squat", "quads", %w[ glutes ], "dumbbells" ],
      [ "Deadlift", "hamstrings", %w[ glutes back ], "barbell" ],
      [ "Romanian Deadlift", "hamstrings", %w[ glutes back ], "barbell" ],
      [ "Leg Curl", "hamstrings", [], "machine" ],
      [ "Hip Thrust", "glutes", %w[ hamstrings ], "barbell" ],
      [ "Calf Raise", "calves", [], "machine" ],
      [ "Biceps Curl", "biceps", [], "dumbbells" ],
      [ "Triceps Pushdown", "triceps", [], "cable" ]
    ],
    "bodyweight" => [
      [ "Pull-up", "back", %w[ biceps ], "pull-up bar" ],
      [ "Chin-up", "back", %w[ biceps ], "pull-up bar" ],
      [ "Muscle-up", "back", %w[ chest triceps ], "pull-up bar" ],
      [ "Inverted Row", "back", %w[ biceps ], "rings" ],
      [ "Dip", "chest", %w[ triceps shoulders ], "parallel bars" ],
      [ "Ring Dip", "chest", %w[ triceps shoulders ], "rings" ],
      [ "Push-up", "chest", %w[ triceps shoulders ], nil ],
      [ "Pike Push-up", "shoulders", %w[ triceps ], nil ],
      [ "Handstand Push-up", "shoulders", %w[ triceps ], nil ],
      [ "Pistol Squat", "quads", %w[ glutes ], nil ],
      [ "Nordic Curl", "hamstrings", [], nil ],
      [ "Hanging Leg Raise", "abs", [], "pull-up bar" ]
    ],
    "hold" => [
      [ "Plank", "abs", [], nil ],
      [ "Hollow Hold", "abs", [], nil ],
      [ "L-sit", "abs", %w[ triceps ], "parallel bars" ],
      [ "Handstand", "shoulders", %w[ abs ], nil ],
      [ "Tuck Planche", "shoulders", %w[ chest abs ], "parallel bars" ],
      [ "Advanced Tuck Planche", "shoulders", %w[ chest abs ], "parallel bars" ],
      [ "Straddle Planche", "shoulders", %w[ chest abs ], "parallel bars" ],
      [ "Tuck Front Lever", "back", %w[ abs ], "pull-up bar" ],
      [ "Advanced Tuck Front Lever", "back", %w[ abs ], "pull-up bar" ],
      [ "Straddle Front Lever", "back", %w[ abs ], "pull-up bar" ],
      [ "Dead Hang", "back", [], "pull-up bar" ]
    ]
  }.freeze

  def self.add_to(user)
    user.with_lock do
      taken = user.exercises.pluck(:name).map(&:downcase)

      LIST.flat_map do |tracking_type, rows|
        rows.reject { |name, *| taken.include?(name.downcase) }.map do |name, primary_muscle, secondary_muscles, equipment|
          user.exercises.create!(name:, tracking_type:, primary_muscle:, secondary_muscles:, equipment:)
        end
      end
    end
  end
end
