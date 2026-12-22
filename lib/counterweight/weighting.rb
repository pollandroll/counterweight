module Counterweight
  # One run of a scheme over a set of rows: rakes each group, then scales the
  # groups to their targets if the scheme sets any.
  class Weighting
    # groups: { name => Group }
    # group_targets: { name => share of the weighted total, as a fraction }
    # total: the weighted total to scale to; 0 for none.
    # raking_options: the settings Raking takes.
    def initialize(rows, groups, group_targets, total:, **raking_options)
      @rows = rows
      @groups = groups
      @group_targets = group_targets
      @total = total
      @raking_options = raking_options
      @selection = Selection.new(rows)
      @members = groups.transform_values { @selection.indices(it.filter) }
    end

    def result
      check_group_targets unless @group_targets.empty?
      rakings = rake_groups
      fill_and_scale

      report = rakings.to_h { |name, raking| [name, summary(name, raking)] }
      # A copy, so that sorting or filtering the caller's array afterwards
      # cannot shift the rows away from their weights.
      Result.new(weights: @weights, report:, rows: @rows.dup)
    end

    private

    # { name => Raking }, once every group is known to have rows to rake in
    # each category with a target.
    def rake_groups
      complete = @groups.transform_values { complete_indices(it) }
      check_empty_categories(complete)
      @weights = Array.new(@rows.size)
      @groups.to_h { |name, group| [name, rake(group, complete[name])] }
    end

    # The places of the rows of a group that are raked: those with an answer
    # for every target variable.
    def complete_indices(group)
      check_columns(group)
      complete = @members[group.name].select { group.complete?(@rows[it]) }
      raise NoCompleteRowsError, no_complete_rows(group) if complete.empty?

      complete
    end

    # Raking would skip a category nobody is in and keep the targets of the
    # others, so the weights would add up to less than the number of rows.
    # Every group is checked before any is raked, to report them all at once.
    def check_empty_categories(complete)
      empty = @groups.flat_map { |name, group| group.empty_categories(@rows.values_at(*complete[name])) }
      raise EmptyCategoryError, empty if empty.any?
    end

    # Rakes the complete rows of a group and writes their weights at their
    # place. A row in several groups ends with the weight of the last one.
    def rake(group, complete)
      raking = Raking.new(@rows.values_at(*complete), group.targets, **@raking_options).run
      complete.zip(raking.weights) { |index, weight| @weights[index] = weight }
      raking
    end

    # A total alone scales the raked rows only, so it comes before the rows
    # that were not raked, for want of an answer, get their weight of 1.
    def fill_and_scale
      scale_to_total if @total.positive? && @group_targets.empty?
      @members.each_value { |indices| indices.each { @weights[it] ||= 1.0 } }
      scale_groups unless @group_targets.empty?
    end

    def check_columns(group)
      missing = group.columns.find { !@selection.column?(it) }
      raise InvalidTargetsError, %(Column "#{missing}" not found in the rows.) if missing
    end

    def no_complete_rows(group)
      message = 'No row has an answer for every target variable'
      group.name == Rim::DEFAULT_GROUP ? "#{message}." : %(#{message} in the group "#{group.name}".)
    end

    def check_group_targets
      unless @group_targets.keys.to_set == @groups.keys.to_set
        raise InvalidGroupTargetsError, 'Group targets must name every group of the scheme, and only those.'
      end
      return if @members.values.flatten.uniq!.nil?

      raise InvalidGroupTargetsError, 'Group targets need every row to be in one group at most.'
    end

    # Rescales each group so that it holds its share of the weighted total:
    # the total asked for, or else the number of rows in a group.
    def scale_groups
      weighted = @total.positive? ? @total : @weights.count { it }
      @members.each do |name, indices|
        scale = indices.size / weighted.to_f
        indices.each { @weights[it] = (@group_targets[name] * @weights[it]) / scale }
      end
    end

    # Rescales the raked rows, the only ones with a weight so far, so that
    # they add up to the total. As in weightipy, the rows that were not raked
    # then keep their weight of 1.
    def scale_to_total
      scale = @weights.count { it } / @total.to_f
      @weights.map! { it && (it / scale) }
    end

    # As in weightipy, the totals cover every row of the group, as finally
    # weighted, while the other figures only cover the rows that were raked,
    # before any scaling to group targets or to a total.
    def summary(name, raking)
      members = @members[name]
      min_weight, max_weight = raking.weights.minmax
      Summary.new(
        unweighted_total: members.size,
        raked_total: raking.weights.size,
        weighted_total: @weights.values_at(*members).sum,
        efficiency: Counterweight.weighting_efficiency(raking.weights),
        iterations: raking.iterations,
        min_weight:,
        max_weight:,
        converged: raking.converged?,
        fit: raking.fit
      )
    end
  end
end
