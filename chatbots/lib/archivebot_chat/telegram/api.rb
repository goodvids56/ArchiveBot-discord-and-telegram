require 'json'
require 'net/http'
require 'uri'

module ArchiveBotChat
  module Telegram
    ##
    # A minimal Telegram Bot API client: the handful of methods the bot uses,
    # over Net::HTTP.  See https://core.telegram.org/bots/api
    class Api
      class Error < StandardError
        attr_reader :code

        def initialize(message, code = nil)
          super(message)
          @code = code
        end
      end

      DEFAULT_BASE = 'https://api.telegram.org'.freeze

      def initialize(token, base_url: DEFAULT_BASE, timeout: 10)
        @token = token
        @base = base_url.chomp('/')
        @timeout = timeout
      end

      # Calls a Bot API method and returns its "result".  Long-polling calls
      # pass a longer read timeout.
      def call(method, params = {}, read_timeout: @timeout)
        uri = URI("#{@base}/bot#{@token}/#{method}")
        request = Net::HTTP::Post.new(uri)
        request['Content-Type'] = 'application/json'
        request.body = JSON.generate(params)

        response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                                                       open_timeout: @timeout, read_timeout: read_timeout) do |http|
          http.request(request)
        end

        body = begin
          JSON.parse(response.body.to_s)
        rescue JSON::ParserError
          {}
        end

        unless body['ok']
          raise Error.new("Telegram #{method} failed: #{body['description'] || "HTTP #{response.code}"}",
                          body['error_code'] || response.code.to_i)
        end

        body['result']
      end

      def get_me
        call('getMe')
      end

      def get_updates(offset:, timeout: 50)
        call('getUpdates', { offset: offset, timeout: timeout, allowed_updates: %w(message) },
             read_timeout: timeout + 15)
      end

      def send_message(chat_id:, text:, reply_to_message_id: nil, message_thread_id: nil)
        params = { chat_id: chat_id, text: text, link_preview_options: { is_disabled: true } }
        params[:message_thread_id] = message_thread_id if message_thread_id
        if reply_to_message_id
          params[:reply_parameters] = { message_id: reply_to_message_id, allow_sending_without_reply: true }
        end

        call('sendMessage', params)
      end

      def get_chat_member(chat_id:, user_id:)
        call('getChatMember', chat_id: chat_id, user_id: user_id)
      end

      def set_my_commands(commands)
        call('setMyCommands', commands: commands)
      end
    end
  end
end
