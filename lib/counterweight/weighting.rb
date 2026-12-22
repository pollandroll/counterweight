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
      @indices_by_code = {}
      @members = groups.transform_values { members(it.filter) }
    end

    def result
      check_group_targets unless @group_targets.empty?
      @weights = Array.new(@rows.size)
      rakings = @groups.transform_values { rake(it) }
      fill_and_scale

      Result.new(weights: @weights, report: rakings.to_h { |name, raking| [name, summary(name, raking)] })
    end

    private

    # The indices of the rows a filter keeps, in row order.
    def members(filter)
      return @rows.each_index.select { filter.call(@rows[it]) } if filter.respond_to?(:call)

      (filter || {}).map { |column, codes| matching(column, codes) }.reduce(:&) || @rows.each_index.to_a
    end

    # Rows are indexed once per filter column, whatever the number of groups.
    def matching(column, codes)
      @indices_by_code[column] ||= @rows.each_index.group_by { Raking.normalize(@rows[it][column]) }
      indices = @indices_by_code[column].values_at(*codes).compact
      indices.one? ? indices.first : indices.flatten.sort
    end

    # Rakes the rows of a group and writes their weights at their place. A row
    # in several groups ends with the weight of the last one.
    def rake(group)
      check_columns(group)
      complete = @members[group.name].select { group.complete?(@rows[it]) }
      raise NoCompleteRowsError, no_complete_rows(group) if complete.empty?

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
      missing = group.columns.find { |column| @rows.none? { it.key?(column) } }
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
        weighted_total: @weights.values_at(*members).sum,
        efficiency: Counterweight.weighting_efficiency(raking.weights),
        iterations: raking.iterations,
        min_weight:,
        max_weight:,
        converged: raking.converged?
      )
    end
  end
end
