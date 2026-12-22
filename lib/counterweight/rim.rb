module Counterweight
  # A weighting scheme: one or several groups of rows, each with its own
  # targets, and the raking settings. Port of weightipy's Rim class.
  class Rim
    # The name of the group of a scheme that names none, as in weightipy.
    DEFAULT_GROUP = '_default_name_'.freeze

    # group_targets: the share of the weighted total each group should hold,
    # as set; empty when the groups are left at their own size.
    attr_reader :name, :max_iterations, :convcrit, :cap, :cap_slack, :total, :groups, :group_targets

    # name: optional label for the scheme.
    # cap: maximum weight, strictly above 1; 0 for none.
    # cap_slack: 0 holds every weight to the cap exactly; WEIGHTIPY_CAP_SLACK
    # caps as weightipy does, letting weights exceed the cap by that much.
    # total: the weighted total to scale the weights to; 0 leaves them at a
    # mean of 1.
    def initialize(name = nil, max_iterations: 1000, convcrit: 0.01, cap: 0, cap_slack: 0, total: 0)
      raise InvalidCapError, 'Cap may not be less than or equal to 1.' if cap.positive? && cap <= 1
      raise ArgumentError, 'Total may not be negative.' if total.negative?

      @name = name
      @max_iterations = max_iterations
      @convcrit = convcrit
      @cap = cap
      @cap_slack = cap_slack
      @total = total
      @groups = {}
      @group_targets = {}
    end

    # A scheme from a targets hash, plain or segmented: see Targets for its
    # shapes. Counts and shares are both taken, and brought to percentages.
    # options: the settings Rim.new takes.
    def self.from_h(targets, name = nil, **)
      Targets.apply(new(name, **), targets)
    end

    # A scheme whose targets are derived from reference rows, or from a table
    # of totals: see Targets.from_rows and Targets.from_long_rows.
    def self.from_rows(rows, name = nil, columns:, frequency:, segment_by: nil, **)
      Targets.apply(new(name, **), Targets.from_rows(rows, columns:, frequency:, segment_by:), derived: true)
    end

    def self.from_long_rows(rows, name = nil, variable:, category:, value:, segment_by: nil, **)
      targets = Targets.from_long_rows(rows, variable:, category:, value:, segment_by:)
      Targets.apply(new(name, **), targets, derived: true)
    end

    def initialize_copy(source)
      super
      @groups = source.groups.dup
    end

    # Sets the targets of the scheme's only group, keeping its filter;
    # group_name names or renames it. In a scheme with several groups,
    # replaces the targets of the group named. See Group for the shape of
    # targets.
    def set_targets(targets, group_name: nil)
      existing = groups.size > 1 ? named_group(group_name) : groups.each_value.first
      name = group_name || existing&.name || DEFAULT_GROUP
      group = Group.new(name, targets:, filter: existing&.filter)
      # Only a scheme's sole group can change name, so no other group moves.
      groups.clear unless existing&.name == name
      groups[name] = group
      self
    end

    # Adds a group, or replaces the one of that name. See Group for the shapes
    # of filter and targets; the filter can also be given as a block. A row in
    # several groups takes its weight from the last of them.
    def add_group(name, targets:, filter: nil, &block)
      groups[name] = Group.new(name, targets:, filter: filter || block)
      self
    end

    # shares: { group name => share }, as percentages adding up to 100 or as
    # fractions adding up to 1. An empty hash leaves the groups at their own
    # size.
    def group_targets=(shares)
      group_share_divisor(shares) unless shares.empty?
      @group_targets = shares.dup
    end

    # rows: an array of hashes holding one key per target column.
    #
    # A row in no group gets no weight (nil). Within a group, a row with a
    # missing answer (nil or NaN) for any target variable is left out of the
    # raking and gets a weight of 1.
    def weight(rows)
      raise InvalidTargetsError, 'The scheme has no targets.' if groups.empty?

      Weighting.new(rows, groups, group_fractions, total:, max_iterations:, convcrit:, cap:, cap_slack:).result
    end

    # What in the rows does not fit the scheme, as an array of Issue: an empty
    # group, a missing column, missing answers, categories on one side only.
    def validate(rows)
      Validation.new(rows, groups).issues
    end

    # Raises ValidationError when #validate finds an error; returns the
    # warnings otherwise.
    def validate!(rows)
      issues = validate(rows)
      raise ValidationError, issues if issues.any?(&:error?)

      issues
    end

    private

    def group_share_divisor(shares)
      sum = shares.values.sum
      divisor = [1.0, 100.0].find { (sum - it).abs <= Group::TARGET_SUM_TOLERANCE * it / 100 }
      divisor || raise(InvalidGroupTargetsError, "Group targets add up to #{sum}, not to 100 or to 1.")
    end

    def group_fractions
      return {} if group_targets.empty?

      divisor = group_share_divisor(group_targets)
      group_targets.transform_values { it / divisor }
    end

    def named_group(name)
      groups.fetch(name) { raise ArgumentError, 'The scheme has several groups: give the name of one as group_name.' }
    end
  end
end
