module ArchiveBotChat
  module Telegram
    MESSAGE_LIMIT = 4096

    ##
    # A Telegram command.  Channel output is sent as a reply to the command.
    # Private output (/pending) goes to the user's private chat with the bot,
    # or to the group if the user has never started a private chat with it.
    class MessageContext < ArchiveBotChat::Context
      def initialize(message:, api:, access:)
        super()
        @message = message
        @api = api
        @access = access
        @from = message['from'] || {}
        @chat = message['chat'] || {}
      end

      def user_name
        return @from['username'] if @from['username']

        name = [@from['first_name'], @from['last_name']].compact.join(' ').strip
        name.empty? ? @from['id'].to_s : name
      end

      # "telegram:<chat id>", or "telegram:<chat id>/<topic id>" for a forum
      # topic, so finish notifications land in the same topic.
      def channel_name
        "telegram:#{Bot.format_target(@chat['id'], thread_id)}"
      end

      def op?
        return @op if defined?(@op)

        @op = @access.op?(@from, @chat)
      end

      def voiced?
        return @voiced if defined?(@voiced)

        @voiced = @access.voiced?(@from, @chat)
      end

      def deliver(public_lines, private_lines)
        Text.chunk(public_lines, MESSAGE_LIMIT).each_with_index do |chunk, i|
          send_to_chat(chunk, reply: i.zero?)
        end

        return if private_lines.empty?

        chunks = Text.chunk(private_lines, MESSAGE_LIMIT)

        if @chat['type'] == 'private'
          chunks.each_with_index { |chunk, i| send_to_chat(chunk, reply: i.zero?) }
          return
        end

        begin
          chunks.each { |chunk| @api.send_message(chat_id: @from['id'], text: chunk) }
        rescue Api::Error
          chunks.each_with_index { |chunk, i| send_to_chat(chunk, reply: i.zero?) }
        end
      end

      private

      def thread_id
        @message['message_thread_id'] if @message['is_topic_message']
      end

      def send_to_chat(text, reply:)
        @api.send_message(chat_id: @chat['id'], text: text, message_thread_id: thread_id,
                          reply_to_message_id: reply ? @message['message_id'] : nil)
      end
    end
  end
end
