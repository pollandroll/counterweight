module Counterweight
  # weights: one per input row, in the same order; nil for a row in no group.
  # report: { group name => Summary }.
  #
  # A result also keeps the rows that were weighted, for #weights_by alone:
  # they are not a member, so that respondents' answers stay out of what is
  # printed, compared or exported (inspect, ==, to_h, Marshal, YAML). A result
  # that was dumped and loaded, or copied by #with, no longer holds them.
  Result = Data.define(:weights, :report) do
    def initialize(weights:, report:, rows: nil)
      @rows = rows
      super(weights:, report:)
    end

    # The summary of a scheme that has a single group.
    def summary
      raise Error, 'This scheme has several groups: read #report instead.' unless report.size == 1

      report.each_value.first
    end

    # The weights as a hash, keyed by the value each row holds in a column
    # that identifies it: { row[column] => weight }. A row in no group is kept,
    # with a weight of nil. As for a code, 501.0 and 501 are the same value,
    # and the key is then the integer.
    def weights_by(column)
      raise Error, 'This result does not hold the rows it was computed from.' if @rows.nil?

      indices = {}
      @rows.each_with_index do |row, index|
        value = identifier(row, column, index)
        raise InvalidColumnError, same_value(column, indices[value], index) if indices.key?(value)

        indices[value] = index
      end
      indices.transform_values { weights[it] }
    end

    # Marshal would otherwise dump the rows with the result, and then fail to
    # load it.
    def marshal_dump
      to_h
    end

    def marshal_load(members)
      initialize(**members)
    end

    def encode_with(coder)
      coder.map = to_h.transform_keys(&:to_s)
    end

    private

    # What identifies a row. As for an answer, nil and NaN are no value.
    def identifier(row, column, index)
      value = Raking.normalize(row[column])
      return value unless value.nil?

      raise InvalidColumnError, %(The row at index #{index} has no value for "#{column}".)
    end

    # The message names the rows and not the value, which may identify a
    # respondent and would end up in logs.
    def same_value(column, first, second)
      %(The rows at index #{first} and #{second} hold the same value for "#{column}".)
    end
  end
end
