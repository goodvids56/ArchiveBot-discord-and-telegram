module ArchiveBotChat
  ##
  # The commands the chat bots offer as slash commands (Discord) and as
  # Telegram's command menu, and how each one is turned into the "!command"
  # text that CommandRouter understands.
  #
  # Prefix commands need no table: their text is matched directly, so every
  # IRC alias (!a, !ao, !ig, !d, !con, ...) works as a prefix command too.
  module Commands
    Option = Struct.new(:type, :name, :description, :required, :choices, :min_value, :max_value,
                        keyword_init: true)

    Command = Struct.new(:name, :aliases, :description, :usage, :options, :ephemeral, :builder,
                         keyword_init: true) do
      # Builds router text from slash command option values (a hash keyed by
      # option name).  Returns nil when a required value is missing.
      def to_text(values)
        values = (values || {}).each_with_object({}) do |(k, v), h|
          h[k.to_s] = v.is_a?(String) ? v.gsub(/\s+/, ' ').strip : v
        end

        return nil if options.any? { |o| o.required && blank?(values[o.name]) }

        builder.call(values).strip
      end

      private

      def blank?(value)
        value.nil? || (value.respond_to?(:empty?) && value.empty?)
      end
    end

    def self.opt(type, name, description, required: false, choices: nil, min_value: nil, max_value: nil)
      Option.new(type: type, name: name, description: description, required: required,
                 choices: choices, min_value: min_value, max_value: max_value)
    end

    JOB = opt(:string, 'job', 'Job ID (shown when the job was queued)', required: true)

    ARCHIVE_OPTIONS = [
      opt(:string, 'url', 'URL to archive', required: true),
      opt(:string, 'options', 'Job options, e.g. --ignore-sets=blogs,forums --explain="site closing"'),
      opt(:boolean, 'url_file', 'The URL is a text file listing URLs to archive (operators only)')
    ].freeze

    def self.archive_text(cmd, v)
      file = v['url_file'] ? '< ' : ''
      "!#{cmd} #{file}#{v['url']} #{v['options']}"
    end

    ALL = [
      Command.new(
        name: 'archive', aliases: %w(a),
        description: 'Archive a website, following links recursively',
        usage: 'archive URL [--options]',
        options: ARCHIVE_OPTIONS,
        builder: ->(v) { archive_text('archive', v) }
      ),
      Command.new(
        name: 'archiveonly', aliases: %w(ao),
        description: 'Archive a single page (or a list of URLs) without recursion',
        usage: 'archiveonly URL [--options]',
        options: ARCHIVE_OPTIONS,
        builder: ->(v) { archive_text('archiveonly', v) }
      ),
      Command.new(
        name: 'status', aliases: [],
        description: 'Show the job queue, or the status of one job or URL',
        usage: 'status [JOB_ID|URL]',
        options: [opt(:string, 'target', 'Job ID or URL (leave empty for a summary)')],
        builder: ->(v) { "!status #{v['target']}" }
      ),
      Command.new(
        name: 'abort', aliases: [],
        description: 'Abort a job',
        usage: 'abort JOB_ID',
        options: [JOB],
        builder: ->(v) { "!abort #{v['job']}" }
      ),
      Command.new(
        name: 'ignore', aliases: %w(ig),
        description: 'Add an ignore pattern (a regular expression) to a job',
        usage: 'ignore JOB_ID PATTERN',
        options: [JOB, opt(:string, 'pattern', 'Regular expression of URLs to skip', required: true)],
        builder: ->(v) { "!ignore #{v['job']} #{v['pattern']}" }
      ),
      Command.new(
        name: 'unignore', aliases: %w(ug unig),
        description: 'Remove an ignore pattern from a job',
        usage: 'unignore JOB_ID PATTERN',
        options: [JOB, opt(:string, 'pattern', 'Pattern to remove, exactly as it was added', required: true)],
        builder: ->(v) { "!unignore #{v['job']} #{v['pattern']}" }
      ),
      Command.new(
        name: 'ignoreset', aliases: %w(igset),
        description: 'Add named sets of ignore patterns to a job',
        usage: 'ignoreset JOB_ID SET[,SET...]',
        options: [JOB, opt(:string, 'sets', 'Comma-separated ignore set names, e.g. blogs,forums', required: true)],
        builder: ->(v) { "!ignoreset #{v['job']} #{v['sets']}" }
      ),
      Command.new(
        name: 'ignorereports', aliases: %w(igrep igon igoff),
        description: 'Show or hide ignore pattern reports for a job',
        usage: 'ignorereports JOB_ID on|off',
        options: [JOB, opt(:string, 'mode', 'Show reports?', required: true, choices: { 'on' => 'on', 'off' => 'off' })],
        builder: ->(v) { "!ignorereports #{v['job']} #{v['mode']}" }
      ),
      Command.new(
        name: 'delay', aliases: %w(d),
        description: 'Set the delay between requests of a job, in milliseconds',
        usage: 'delay JOB_ID MIN MAX',
        options: [JOB,
                  opt(:integer, 'min', 'Minimum delay (ms)', required: true, min_value: 0, max_value: 9_999_999),
                  opt(:integer, 'max', 'Maximum delay (ms)', required: true, min_value: 0, max_value: 9_999_999)],
        builder: ->(v) { "!delay #{v['job']} #{v['min']} #{v['max']}" }
      ),
      Command.new(
        name: 'concurrency', aliases: %w(con concurrent),
        description: 'Set how many workers a job uses',
        usage: 'concurrency JOB_ID LEVEL',
        options: [JOB, opt(:integer, 'level', 'Number of workers', required: true, min_value: 1, max_value: 99)],
        builder: ->(v) { "!concurrency #{v['job']} #{v['level']}" }
      ),
      Command.new(
        name: 'yahoo', aliases: [],
        description: 'Put a job in Yahoo! mode (no delay, many workers)',
        usage: 'yahoo JOB_ID',
        options: [JOB],
        builder: ->(v) { "!yahoo #{v['job']}" }
      ),
      Command.new(
        name: 'expire', aliases: [],
        description: 'Expire a finished job so its URL can be archived again (operators only)',
        usage: 'expire JOB_ID',
        options: [JOB],
        builder: ->(v) { "!expire #{v['job']}" }
      ),
      Command.new(
        name: 'explain', aliases: %w(ex reason),
        description: 'Add a note to a job explaining why it is being archived',
        usage: 'explain JOB_ID NOTE',
        options: [JOB, opt(:string, 'note', 'Why this site is being archived', required: true)],
        builder: ->(v) { "!explain #{v['job']} #{v['note']}" }
      ),
      Command.new(
        name: 'whereis', aliases: %w(w),
        description: 'Show which pipeline a job is running on',
        usage: 'whereis JOB_ID',
        options: [JOB],
        builder: ->(v) { "!whereis #{v['job']}" }
      ),
      Command.new(
        name: 'pending', aliases: [],
        description: 'List the jobs waiting in the queue',
        usage: 'pending',
        options: [],
        ephemeral: true,
        builder: ->(_v) { '!pending' }
      ),
      Command.new(
        name: 'help', aliases: [],
        description: 'List ArchiveBot commands',
        usage: 'help',
        options: [],
        ephemeral: true,
        builder: ->(_v) { '!help' }
      )
    ].freeze

    BY_NAME = ALL.each_with_object({}) { |c, h| h[c.name] = c }.freeze

    module_function

    def find(name)
      BY_NAME[name.to_s]
    end

    # Help text listing every command.  prefix is how the platform writes a
    # prefix command ("!"); slash says whether slash commands exist too.
    def help_lines(prefix: '!', slash: true)
      lines = ['ArchiveBot commands' + (slash ? " (as /slash commands or with the #{prefix} prefix):" : ':')]

      ALL.each do |c|
        aliases = c.aliases.empty? ? '' : " (also #{c.aliases.map { |a| prefix + a }.join(', ')})"
        lines << "#{prefix}#{c.usage}#{aliases}: #{c.description}"
      end

      lines << 'Archive options: --ignore-sets=SET,SET --no-offsite-links --user-agent-alias=NAME ' \
               '--explain="NOTE" --delay=MS --concurrency=N --pipeline=NAME --large'
      lines << 'Docs: https://archivebot.readthedocs.io/en/latest/'
      lines
    end
  end
end
