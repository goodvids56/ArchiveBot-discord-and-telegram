require 'logger'

module ArchiveBotChat
  ##
  # Matches "!command ..." text and runs the matching Brain method.
  #
  # The routes copy the handlers in bot/bot.rb, using the same patterns, so
  # a command behaves the same on IRC, Discord and Telegram.  Platforms first
  # rewrite their own syntax (a custom prefix, "/cmd@BotName", a slash
  # command's options) into this text form.
  class CommandRouter
    Route = Struct.new(:pattern, :handler)

    IDENT = CommandPatterns::IDENT

    attr_reader :brain, :logger

    def initialize(brain, help_lines: Commands.help_lines, logger: Logger.new($stderr))
      @brain = brain
      @help_lines = help_lines
      @logger = logger
      @routes = build_routes
    end

    # Runs the command in text.  Returns true if the text was a command,
    # false otherwise.  Replies are buffered in ctx; the caller flushes them.
    def dispatch(text, ctx)
      text = text.to_s.strip
      route, md = match(text)
      return false unless route

      reset_thread_state

      begin
        route.handler.call(ctx, *md.captures)
      rescue StandardError => e
        logger.error("Command #{text.inspect} failed: #{e.class}: #{e.message}")
        logger.error(e.backtrace.first(10).join("\n")) if e.backtrace
        ctx.safe_reply('Sorry, something went wrong while running that command.')
      ensure
        reset_thread_state
      end

      true
    end

    def command?(text)
      !match(text.to_s.strip).first.nil?
    end

    private

    def match(text)
      @routes.each do |route|
        md = route.pattern.match(text)
        return [route, md] if md
      end

      [nil, nil]
    end

    # Brain keeps batching and silencing flags in thread-local variables and
    # only clears some of them when a command finishes normally.  Chat
    # platforms may run many commands on one thread, so clear them around
    # every command.
    def reset_thread_state
      c = Thread.current
      c[:batch_mode] = false
      c[:buf] = []
      c[:silent] = false
    end

    def find_job(ident, ctx, &block)
      brain.find_job(ident, ctx, &block)
    end

    def build_routes
      b = brain
      routes = []
      on = ->(pattern, &handler) { routes << Route.new(pattern, handler) }

      on.(CommandPatterns::ARCHIVE) { |m, target, params| b.request_archive(m, target, params) }
      on.(CommandPatterns::ARCHIVE_FILE) { |m, target, params| b.request_archive(m, target, params, :inf, true) }
      on.(CommandPatterns::ARCHIVEONLY) { |m, target, params| b.request_archive(m, target, params, :shallow) }
      on.(CommandPatterns::ARCHIVEONLY_FILE) { |m, target, params| b.request_archive(m, target, params, :shallow, true) }

      on.(/\A!status\s*\Z/) { |m| b.request_summary(m) }
      on.(/\A!status (#{IDENT})\s*\Z/) { |m, ident| find_job(ident, m) { |j| b.request_status(m, j) } }
      on.(/\A!status (#{b.url_pattern})\s*\Z/) { |m, url| b.request_status_by_url(m, url) }

      on.(CommandPatterns::IGNORE) { |m, ident, pattern| find_job(ident, m) { |j| b.add_ignore_pattern(m, j, pattern) } }
      on.(CommandPatterns::UNIGNORE) { |m, ident, pattern| find_job(ident, m) { |j| b.remove_ignore_pattern(m, j, pattern) } }
      on.(/\A!ig(?:nore)?set (#{IDENT}) (.+)/) { |m, ident, sets| find_job(ident, m) { |j| b.add_ignore_sets(m, j, sets) } }

      on.(/\A!expire (#{IDENT})\s*\Z/) { |m, ident| find_job(ident, m) { |j| b.expire(m, j) } }
      on.(CommandPatterns::SET_DELAY) { |m, ident, min, max| find_job(ident, m) { |j| b.set_delay(j, min, max, m) } }
      on.(CommandPatterns::SET_CONCURRENCY) { |m, ident, level| find_job(ident, m) { |j| b.set_concurrency(j, level, m) } }
      on.(/\A!yahoo (#{IDENT})\s*\Z/) { |m, ident| find_job(ident, m) { |j| b.yahoo(j, m) } }
      on.(/\A!abort (#{IDENT})\s*\Z/) { |m, ident| find_job(ident, m) { |j| b.initiate_abort(m, j) } }

      on.(/\A(?:!igrep|!ignorereports) (#{IDENT})\s+(on|off)\s*\Z/) do |m, ident, mode|
        find_job(ident, m) { |j| b.toggle_ignores(m, j, mode == 'on') }
      end
      on.(/\A!igoff (#{IDENT})\s*\Z/) { |m, ident| find_job(ident, m) { |j| b.toggle_ignores(m, j, false) } }
      on.(/\A!igon (#{IDENT})\s*\Z/) { |m, ident| find_job(ident, m) { |j| b.toggle_ignores(m, j, true) } }

      on.(/\A!pending\s*\Z/) { |m| b.show_pending(m) }

      on.(/\A!(?:ex(?:plain)?|reason) (#{IDENT}) (.+)\Z/) { |m, ident, note| find_job(ident, m) { |j| b.add_note(m, j, note) } }
      on.(CommandPatterns::WHEREIS) { |m, ident| find_job(ident, m) { |j| b.whereis(m, j) } }

      on.(/\A!(?:help|commands)\s*\Z/) { |m| @help_lines.each { |l| m.safe_reply(l) } }

      routes
    end
  end
end
