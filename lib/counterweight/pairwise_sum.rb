module Counterweight
  # Sums floats in the same order as numpy (pairwise summation), so that the
  # raking loop rounds exactly as weightipy's does. The loop stops on a
  # comparison between two sums: a different rounding in the last bit can
  # change the number of iterations.
  module PairwiseSum
    BLOCK = 128

    module_function

    def sum(values, from = 0, size = values.size)
      return small_sum(values, from, from + size) if size < 8
      return block_sum(values, from, size) if size <= BLOCK

      half = size / 2
      half -= half % 8
      sum(values, from, half) + sum(values, from + half, size - half)
    end

    def small_sum(values, index, stop, total = 0.0)
      while index < stop
        total += values[index]
        index += 1
      end
      total
    end

    # Eight running sums, as numpy's unrolled loop keeps. Written out with
    # locals because this is the hot spot of the raking loop.
    def block_sum(values, from, size) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
      s0, s1, s2, s3, s4, s5, s6, s7 = values[from, 8]
      index = from + 8
      stop = from + size - (size % 8)
      while index < stop
        s0 += values[index]
        s1 += values[index + 1]
        s2 += values[index + 2]
        s3 += values[index + 3]
        s4 += values[index + 4]
        s5 += values[index + 5]
        s6 += values[index + 6]
        s7 += values[index + 7]
        index += 8
      end
      small_sum(values, index, from + size, ((s0 + s1) + (s2 + s3)) + ((s4 + s5) + (s6 + s7)))
    end
  end
end
