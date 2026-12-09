require 'logger'

require_relative 'api'
require_relative 'access'
require_relative 'context'

module ArchiveBotChat
  module Telegram
    ##
    # ArchiveBot on Telegram.
    #
    # Commands work two ways:
    #
    # * Telegram bot commands (/archive, /status, ...), listed in the chat's
    #   command menu on startup.  Every IRC alias works too (/a, /ao, /ig, ...),
    #   as does the "/command@BotName" form used in groups;
    # * prefix commands ("!a https://example.com/"), with a configurable
    #   prefix.  In groups, Telegram only shows these to the bot if its privacy
    #   mode is turned off in @BotFather, or if it is a group administrator.
    #
    # Updates are fetched by long polling, so the bot needs no public URL.
    class Bot
      COMMAND_PATTERN = %r{\A/([A-Za-z0-9_]+)(?:@([A-Za-z0-9_]+))?(?:\s+(.*))?\z}m

      # Commands that are Telegram conventions rather than ArchiveBot's own.
      TELEGRAM_ALIASES = { 'start' => 'help' }.freeze

      attr_reader :api, :prefix, :router, :logger

      def initialize(api:, brain:, redis:, access:, prefix: '!', set_commands: true, announce_chats: [],
                     logger: Logger.new($stderr))
        @api = api
        @access = access
        @policy = access.policy
        @prefix = prefix
        @set_commands = set_commands
        @logger = logger
        @router = CommandRouter.new(brain, help_lines: Commands.help_lines(prefix: prefix, slash: true),
                                           logger: logger)
        @notifier = Notifier.new(platform: 'telegram', redis: redis, announce_targets: announce_chats,
                                 logger: logger, send: method(:send_lines))
      end

      def run
        me = api.get_me
        @username = me['username']
        logger.info("Connected to Telegram as @#{@username}")

        register_commands if @set_commands
        @notifier.start

        offset = 0

        loop do
          begin
            updates = api.get_updates(offset: offset)
          rescue StandardError => e
            logger.error("Telegram getUpdates: #{e.class}: #{e.message}")
            sleep 5
            next
          end

          updates.each do |update|
            offset = [offset, update['update_id'].to_i + 1].max
            handle_update(update)
          end
        end
      end

      # Turns message text into router text, or returns nil if the message is
      # not a command for this bot.
      def self.command_text(text, prefix:, bot_username: nil)
        text = text.to_s.strip

        if (md = COMMAND_PATTERN.match(text))
          name, target, args = md.captures
          return nil if target && bot_username && !target.casecmp?(bot_username)

          name = name.downcase
          name = TELEGRAM_ALIASES.fetch(name, name)
          return "!#{name} #{args.to_s.strip}".strip
        end

        return nil if prefix.empty? || !text.start_with?(prefix)

        "!#{text[prefix.length..].strip}"
      end

      # Telegram chat targets are "<chat id>" or "<chat id>/<topic id>".
      def self.format_target(chat_id, thread_id = nil)
        thread_id ? "#{chat_id}/#{thread_id}" : chat_id.to_s
      end

      def self.parse_target(target)
        chat_id, thread_id = target.to_s.split('/', 2)
        [chat_id, thread_id && thread_id.to_i]
      end

      # The command menu shown by Telegram clients.
      def self.menu_commands
        Commands::ALL.map { |c| { command: c.name, description: c.description[0, 256] } }
      end

      def handle_update(update)
        message = update['message']
        return unless message && message['text'] && message['from']
        return if message['from']['is_bot']

        text = self.class.command_text(message['text'], prefix: prefix, bot_username: @username)
        return unless text && router.command?(text)
        return unless @policy.channel_allowed?(message['chat']['id'], message['chat']['username'])

        # Commands may wait on Redis, CouchDB or the Telegram API; run each on
        # its own thread so one slow command does not hold up the others.
        Thread.new do
          ctx = MessageContext.new(message: message, api: api, access: @access)
          router.dispatch(text, ctx)
          ctx.flush
        rescue StandardError => e
          logger.error("Telegram command #{text.inspect}: #{e.class}: #{e.message}")
        end
      end

      private

      def register_commands
        api.set_my_commands(self.class.menu_commands)
      rescue StandardError => e
        logger.error("Could not set the Telegram command menu: #{e.class}: #{e.message}")
      end

      def send_lines(target, lines)
        chat_id, thread_id = self.class.parse_target(target)

        Text.chunk(lines, MESSAGE_LIMIT).each do |chunk|
          api.send_message(chat_id: chat_id, text: chunk, message_thread_id: thread_id)
        end
      end
    end
  end
end
