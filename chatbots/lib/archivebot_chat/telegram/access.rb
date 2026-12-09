module ArchiveBotChat
  module Telegram
    ##
    # Maps Telegram rank onto ArchiveBot's two IRC levels.
    #
    # Operator (+o): a user listed in --op-users (by numeric ID or
    # @username), or the owner or an administrator of the group the command
    # was sent in.
    #
    # Voiced (+v): any operator, or a user listed in --voice-users.
    #
    # Administrator lookups are cached for a minute so a burst of commands
    # does not hit the API every time.
    class Access
      ADMIN_STATUSES = %w(creator administrator).freeze
      CACHE_TTL = 60 # seconds

      attr_reader :policy

      def initialize(policy, api:, clock: -> { Time.now.to_f })
        @policy = policy
        @api = api
        @clock = clock
        @cache = {}
        @lock = Mutex.new
      end

      def op?(user, chat)
        return true if policy.listed_op?(user['id'], user['username'])
        return false if chat['type'] == 'private'

        chat_admin?(chat['id'], user['id'])
      end

      def voiced?(user, chat)
        op?(user, chat) || policy.listed_voice?(user['id'], user['username'])
      end

      private

      def chat_admin?(chat_id, user_id)
        key = [chat_id, user_id]
        now = @clock.call

        @lock.synchronize do
          hit = @cache[key]
          return hit[:value] if hit && now - hit[:at] < CACHE_TTL
        end

        value = begin
          member = @api.get_chat_member(chat_id: chat_id, user_id: user_id)
          ADMIN_STATUSES.include?(member['status'])
        rescue StandardError
          false
        end

        @lock.synchronize { @cache[key] = { value: value, at: now } }
        value
      end
    end
  end
end
