module ArchiveBotChat
  ##
  # One incoming command, as Brain sees it.
  #
  # Brain was written against Cinch::Message and uses only this part of it:
  #
  #   m.safe_reply(text, prefix)    reply in the channel
  #   m.user.nick                   who ran the command
  #   m.user.safe_send(text)        reply privately
  #   m.channel.name                where the command was run
  #   m.channel.opped?(m.user)      is the user an operator?
  #   m.channel.voiced?(m.user)     is the user voiced?
  #
  # Context provides exactly that.  Replies are buffered rather than sent one
  # by one, because chat platforms rate-limit far more strictly than an IRC
  # server queue, and a slash command can only be answered once.  The
  # platform calls #flush after the command has run.
  #
  # Subclasses implement:
  #
  #   user_name        display name, stored as the job's started_by
  #   channel_name     platform-qualified target, stored as started_in
  #                    (e.g. "discord:1234"); finish notifications go there
  #   op?              may use operator-only commands
  #   voiced?          may use the ordinary job commands
  #   deliver(public_lines, private_lines)
  class Context
    User = Struct.new(:context) do
      def nick
        context.user_name
      end

      def safe_send(text)
        context.private_lines << text.to_s
      end
    end

    Channel = Struct.new(:context) do
      def name
        context.channel_name
      end

      def opped?(_user)
        context.op?
      end

      def voiced?(_user)
        context.voiced?
      end
    end

    attr_reader :public_lines, :private_lines

    def initialize
      @public_lines = []
      @private_lines = []
    end

    def user
      @user ||= User.new(self)
    end

    def channel
      @channel ||= Channel.new(self)
    end

    # Cinch prefixes channel replies with "nick: ".  Chat platforms show the
    # reply next to the command (as a reply or interaction response), so the
    # prefix is not needed.
    def safe_reply(text, _prefix = false)
      public_lines << text.to_s
    end

    alias_method :reply, :safe_reply

    def output?
      !(public_lines.empty? && private_lines.empty?)
    end

    def flush
      pub = public_lines.dup
      priv = private_lines.dup
      public_lines.clear
      private_lines.clear
      deliver(pub, priv)
    end

    def user_name
      raise NotImplementedError
    end

    def channel_name
      raise NotImplementedError
    end

    def op?
      false
    end

    def voiced?
      op?
    end

    def deliver(_public_lines, _private_lines)
      raise NotImplementedError
    end
  end
end
