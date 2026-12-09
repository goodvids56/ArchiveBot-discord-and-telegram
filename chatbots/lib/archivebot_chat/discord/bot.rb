require 'discordrb'
require 'json'
require 'logger'

require_relative 'access'
require_relative 'contexts'

module ArchiveBotChat
  module Discord
    ##
    # ArchiveBot on Discord.
    #
    # Commands work two ways:
    #
    # * slash commands (/archive, /status, ...), registered with Discord on
    #   startup, globally or on the servers given with --guilds;
    # * prefix commands typed as messages ("!a https://example.com/"), with
    #   every alias the IRC bot knows.  The prefix is configurable, and
    #   mentioning the bot ("@ArchiveBot status") works as a prefix too.
    class Bot
      # Gateway intents.  MESSAGE_CONTENT is privileged: it must be switched on
      # for the application in the Discord developer portal, or the gateway
      # refuses the connection.  Without it (--no-message-content), prefix
      # commands still work in DMs and when the bot is mentioned.
      MESSAGE_CONTENT_INTENT = 1 << 15
      BASE_INTENTS = Discordrb::INTENTS[:servers] |
                     Discordrb::INTENTS[:server_messages] |
                     Discordrb::INTENTS[:direct_messages]

      OPTION_TYPES = { string: 3, integer: 4, boolean: 5 }.freeze

      attr_reader :prefix, :router, :logger

      def initialize(token:, brain:, redis:, access:, prefix: '!', message_content: true,
                     register_commands: true, guild_ids: [], announce_channels: [],
                     logger: Logger.new($stderr))
        @token = token
        @access = access
        @policy = access.policy
        @prefix = prefix
        @message_content = message_content
        @register_commands = register_commands
        @guild_ids = guild_ids
        @logger = logger
        @router = CommandRouter.new(brain, help_lines: Commands.help_lines(prefix: prefix, slash: true),
                                           logger: logger)
        @notifier = Notifier.new(platform: 'discord', redis: redis, announce_targets: announce_channels,
                                 logger: logger, send: method(:send_lines))
      end

      def run
        intents = BASE_INTENTS
        intents |= MESSAGE_CONTENT_INTENT if @message_content

        @bot = Discordrb::Bot.new(token: @token, intents: intents, ignore_bots: true)

        @bot.ready do
          logger.info("Connected to Discord as #{@bot.profile.username}")
          register_slash_commands if @register_commands && !@registered
          @registered = true
          @notifier.start
        end

        @bot.message { |event| handle_message(event) }

        Commands::ALL.each do |command|
          @bot.application_command(command.name.to_sym) { |event| handle_slash(command, event) }
        end

        @bot.run
      end

      # Turns message text into router text, or returns nil if the message is
      # not addressed to the bot.
      def self.command_text(content, prefix:, bot_id: nil)
        text = content.to_s.strip

        if bot_id && (md = text.match(/\A<@!?#{bot_id}>\s*/))
          text = text[md[0].length..]
          text = text[prefix.length..] if text.start_with?(prefix)
          return "!#{text.strip}"
        end

        return nil if prefix.empty? || !text.start_with?(prefix)

        "!#{text[prefix.length..].strip}"
      end

      # The JSON Discord expects for one slash command.
      def self.command_payload(command)
        {
          name: command.name,
          description: command.description[0, 100],
          type: 1,
          options: command.options.map do |o|
            h = { type: OPTION_TYPES.fetch(o.type), name: o.name, description: o.description[0, 100],
                  required: !!o.required }
            h[:choices] = o.choices.map { |n, v| { name: n, value: v } } if o.choices
            h[:min_value] = o.min_value unless o.min_value.nil?
            h[:max_value] = o.max_value unless o.max_value.nil?
            h
          end
        }
      end

      private

      def handle_message(event)
        return if event.author.bot_account?

        text = self.class.command_text(event.message.content, prefix: prefix, bot_id: @bot.profile.id)
        return unless text && router.command?(text)
        return unless @policy.channel_allowed?(event.channel.id, event.channel.name)

        ctx = MessageContext.new(event: event, access: @access)
        router.dispatch(text, ctx)
        ctx.flush
      rescue StandardError => e
        logger.error("Discord message handler: #{e.class}: #{e.message}")
      end

      def handle_slash(command, event)
        unless @policy.channel_allowed?(event.channel_id)
          event.respond(content: "Sorry, I don't take commands in this channel.", ephemeral: true)
          return
        end

        event.defer(ephemeral: !!command.ephemeral)

        ctx = InteractionContext.new(event: event, access: @access, ephemeral: !!command.ephemeral)
        text = command.to_text(event.options)

        if text.nil? || !router.dispatch(text, ctx)
          ctx.safe_reply("Sorry, I couldn't understand that. Usage: /#{command.usage}")
        end

        ctx.flush
      rescue StandardError => e
        logger.error("Discord /#{command.name}: #{e.class}: #{e.message}")
      end

      def register_slash_commands
        payload = Commands::ALL.map { |c| self.class.command_payload(c) }
        app_id = @bot.profile.id

        if @guild_ids.empty?
          Discordrb::API::Application.bulk_overwrite_global_commands(@bot.token, app_id, payload)
          logger.info("Registered #{payload.length} global slash commands (they can take a while to appear)")
        else
          @guild_ids.each do |guild_id|
            Discordrb::API::Application.bulk_overwrite_guild_commands(@bot.token, app_id, guild_id, payload)
            logger.info("Registered #{payload.length} slash commands on server #{guild_id}")
          end
        end
      rescue StandardError => e
        logger.error("Could not register slash commands: #{e.class}: #{e.message}")
      end

      def send_lines(channel_id, lines)
        Text.chunk(lines, MESSAGE_LIMIT).each do |chunk|
          @bot.send_message(channel_id.to_i, chunk, false, nil, nil, NO_MENTIONS)
        end
      end
    end
  end
end
