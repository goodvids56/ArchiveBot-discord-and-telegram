module ArchiveBotChat
  module Discord
    MESSAGE_LIMIT = 2000

    # Never let echoed user input (URLs, notes, patterns) ping anyone.
    NO_MENTIONS = { parse: [] }.freeze

    ##
    # What prefix and slash commands share: who ran the command and where.
    class BaseContext < ArchiveBotChat::Context
      attr_reader :discord_user, :channel_id

      def initialize(access:, user:, in_server:, channel_id:)
        super()
        @access = access
        @discord_user = user
        @in_server = in_server
        @channel_id = channel_id
      end

      def user_name
        discord_user.username
      end

      def channel_name
        "discord:#{channel_id}"
      end

      def op?
        return @op if defined?(@op)

        @op = @access.op?(discord_user, @in_server)
      end

      def voiced?
        return @voiced if defined?(@voiced)

        @voiced = @access.voiced?(discord_user, @in_server)
      end
    end

    ##
    # A prefix command typed as a message ("!status abc123").  Channel output
    # is sent as a reply to the command; private output (!pending) goes to the
    # user's DMs, or to the channel if their DMs are closed.
    class MessageContext < BaseContext
      def initialize(event:, access:)
        super(access: access, user: event.author, in_server: !event.server.nil?, channel_id: event.channel.id)
        @event = event
      end

      def deliver(public_lines, private_lines)
        Text.chunk(public_lines, MESSAGE_LIMIT).each_with_index do |chunk, i|
          if i.zero?
            @event.message.reply!(chunk, allowed_mentions: NO_MENTIONS, mention_user: false)
          else
            send_to_channel(chunk)
          end
        end

        return if private_lines.empty?

        chunks = Text.chunk(private_lines, MESSAGE_LIMIT)

        begin
          chunks.each { |chunk| discord_user.pm(chunk) }
        rescue StandardError
          chunks.each { |chunk| send_to_channel(chunk) }
        end
      end

      private

      def send_to_channel(chunk)
        @event.channel.send_message(chunk, false, nil, nil, NO_MENTIONS)
      end
    end

    ##
    # A slash command.  The interaction is deferred before the command runs
    # (Discord wants an answer within three seconds, and Redis or CouchDB may
    # be slower); the first chunk of output then replaces the "thinking..."
    # placeholder and the rest follow as follow-up messages.
    #
    # Commands listed as ephemeral (/pending, /help) are answered so only the
    # user sees them, as the IRC bot answers !pending in a private message.
    class InteractionContext < BaseContext
      def initialize(event:, access:, ephemeral:)
        super(access: access, user: event.user, in_server: !event.server_id.nil?, channel_id: event.channel_id)
        @event = event
        @ephemeral = ephemeral
      end

      def deliver(public_lines, private_lines)
        lines = public_lines
        lines += private_lines if @ephemeral

        chunks = Text.chunk(lines, MESSAGE_LIMIT)
        chunks = ['Done.'] if chunks.empty?

        chunks.each_with_index do |chunk, i|
          if i.zero?
            @event.edit_response(content: chunk, allowed_mentions: NO_MENTIONS)
          else
            @event.send_message(content: chunk, allowed_mentions: NO_MENTIONS, ephemeral: @ephemeral)
          end
        end

        return if @ephemeral

        Text.chunk(private_lines, MESSAGE_LIMIT).each do |chunk|
          @event.send_message(content: chunk, allowed_mentions: NO_MENTIONS, ephemeral: true)
        end
      end
    end
  end
end
