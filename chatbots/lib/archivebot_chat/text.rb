module ArchiveBotChat
  module Text
    module_function

    # Joins lines into as few messages as possible, none longer than limit
    # characters.  A single line longer than limit is split hard.
    def chunk(lines, limit)
      chunks = []
      current = +''

      lines.flat_map { |l| l.to_s.split("\n", -1) }.each do |line|
        pieces = line.empty? ? [''] : line.scan(/.{1,#{limit}}/m)

        pieces.each do |piece|
          candidate = current.empty? ? piece : "#{current}\n#{piece}"

          if candidate.length <= limit
            current = candidate
          else
            chunks << current unless current.empty?
            current = piece.dup
          end
        end
      end

      chunks << current unless current.empty?
      chunks
    end

    # Parses a comma-separated option value into a list of stripped,
    # non-empty strings.
    def list(value)
      value.to_s.split(',').map(&:strip).reject(&:empty?)
    end
  end
end
