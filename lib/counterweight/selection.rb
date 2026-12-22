module Counterweight
  # Finds the rows a group filter keeps.
  class Selection
    def initialize(rows)
      @rows = rows
      @indices_by_code = {}
      @columns = {}
    end

    # The indices of the rows a filter keeps, in row order. See Group for the
    # shapes of a filter.
    def indices(filter)
      return @rows.each_index.select { filter.call(@rows[it]) } if filter.respond_to?(:call)

      (filter || {}).map { |column, codes| matching(column, codes) }.reduce(:&) || @rows.each_index.to_a
    end

    # Whether any row holds the column. Asked once per column.
    def column?(column)
      @columns.fetch(column) { @columns[column] = @rows.any? { it.key?(column) } }
    end

    private

    # Rows are indexed once per filter column, whatever the number of groups.
    def matching(column, codes)
      @indices_by_code[column] ||= @rows.each_index.group_by { Raking.normalize(@rows[it][column]) }
      indices = @indices_by_code[column].values_at(*codes).compact
      indices.one? ? indices.first : indices.flatten.sort
    end
  end
end
