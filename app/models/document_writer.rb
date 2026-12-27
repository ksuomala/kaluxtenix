# Saves a record and its nested rows from one JSON document. Omitted fields keep their value;
# a list of children is always the complete list, so rows missing from it are deleted.
class DocumentWriter
  class Invalid < StandardError
    attr_reader :details

    def initialize(details)
      @details = details
      super(details.map { |detail| [ detail[:path].presence, detail[:message] ].compact.join(": ") }.join("; "))
    end
  end

  TARGETS = %w[
    exercise_id set_type superset_group target_reps_min target_reps_max
    target_seconds target_load_kg target_rpe rest_seconds
  ].freeze

  FIELDS = {
    "User" => %w[ time_zone ],
    "Exercise" => %w[ name tracking_type primary_muscle secondary_muscles equipment notes ],
    "Program" => %w[ name notes active starts_on ],
    "PlannedWorkout" => %w[ name week day notes ],
    "PlannedSet" => TARGETS,
    "Workout" => %w[ name planned_workout_id started_at finished_at notes ],
    "WorkoutSet" => TARGETS + %w[ reps seconds load_kg rpe completed_at ],
    "BodyWeight" => %w[ weight_kg ]
  }.freeze

  Children = Data.define(:key, :model, :parent)

  CHILDREN = {
    "Program" => Children.new(key: "workouts", model: "PlannedWorkout", parent: :program),
    "PlannedWorkout" => Children.new(key: "sets", model: "PlannedSet", parent: :planned_workout),
    "Workout" => Children.new(key: "sets", model: "WorkoutSet", parent: :workout)
  }.freeze

  def initialize(user)
    @user = user
    @errors = []
  end

  def write!(record, document)
    record.class.transaction do
      write(record, document, path: "")
      raise Invalid, @errors if @errors.any?
    end
    record
  end

  private
    def write(record, document, path:, nested: false)
      return add_error(path, "must be an object") unless document.is_a?(Hash)

      children = CHILDREN[record.class.name]
      return unless known_fields?(record, document, children, path:, nested:)

      assign(record, document, path:)
      return if errors_under?(path)
      return add_model_errors(record, path) unless record.save

      write_children(record, children, document[children.key], path:) if children && document.key?(children.key)
    end

    def known_fields?(record, document, children, path:, nested:)
      allowed = FIELDS.fetch(record.class.name) + [ children&.key, ("id" if nested) ].compact
      unknown = document.keys - allowed
      unknown.each { |key| add_error(join(path, key), "is not a known field") }
      unknown.empty?
    end

    def assign(record, document, path:)
      document.slice(*FIELDS.fetch(record.class.name)).each do |field, value|
        if (problem = type_problem(record.class, field, value))
          add_error(join(path, field), problem)
        elsif field == "exercise_id"
          record.association(:exercise).writer(exercises[value])
        else
          record[field] = value
        end
      end
    end

    # Rails silently casts malformed values to nil or something else, which would lose data without an error.
    def type_problem(model, field, value)
      type = model.type_for_attribute(field)

      if model.columns_hash[field].array?
        "must be a list of strings" unless value.is_a?(Array) && value.all?(String)
      elsif value.is_a?(Hash) || value.is_a?(Array)
        "must be a single value"
      elsif !value.nil? && type.cast(value).nil?
        { uuid: "must be a UUID", date: "must be a date like 2027-01-31", datetime: "must be an ISO 8601 time" }[type.type]
      end
    end

    def write_children(parent, children, rows, path:)
      list_path = join(path, children.key)
      return add_error(list_path, "must be a list") unless rows.is_a?(Array)

      model = children.model.constantize
      existing = model.where(children.parent => parent).index_by(&:id)

      listed = rows.each_with_index.map do |row, position|
        id = row["id"] if row.is_a?(Hash)
        row_path = "#{list_path}[#{position}]"
        next add_error("#{row_path}.id", "must be a UUID") if id && !id.to_s.match?(ApplicationRecord::UUID_FORMAT)

        child = existing[id&.downcase] || model.new(id:)
        child.association(children.parent).target = parent
        child[model.reflect_on_association(children.parent).foreign_key] = parent.id
        child.assign_attributes(position:, deleted_at: nil)
        write(child, row, path: row_path, nested: true)
        child.id
      end

      existing.except(*listed).each_value(&:soft_delete!)
    end

    def exercises
      @exercises ||= Hash.new { |found, id| found[id] = Exercise.find_by(user: @user, id:) }
    end

    def add_model_errors(record, path)
      record.errors.each { |error| add_error(error.attribute == :base ? path : join(path, error.attribute), error.message) }
    end

    def add_error(path, message)
      @errors << { path:, message: }
      nil
    end

    def errors_under?(path)
      @errors.any? { |error| error[:path].start_with?(path) }
    end

    def join(path, key)
      [ path.presence, key ].compact.join(".")
    end
end
