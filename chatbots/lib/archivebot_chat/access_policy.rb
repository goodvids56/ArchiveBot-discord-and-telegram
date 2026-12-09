require 'set'

module ArchiveBotChat
  ##
  # ArchiveBot on IRC grants rights by channel mode: voiced users (+v) may
  # queue and manage jobs, operators (+o) may also use a few heavier commands
  # (!a < FILE, !expire, queueing past five pending jobs).
  #
  # Chat platforms have no voice or op modes, so each platform maps its own
  # notion of rank onto those two levels.  This class holds what both
  # platforms share: explicit lists of user IDs (or usernames) that are always
  # ops or always voiced, and an optional allow-list of channels or chats in
  # which the bot answers at all.
  class AccessPolicy
    attr_reader :op_users, :voice_users, :channels

    def initialize(op_users: [], voice_users: [], channels: [])
      @op_users = normalize(op_users)
      @voice_users = normalize(voice_users)
      @channels = normalize(channels)
    end

    # Is any of the given identifiers (user ID, username, ...) a listed op?
    def listed_op?(*identifiers)
      match?(op_users, identifiers)
    end

    def listed_voice?(*identifiers)
      match?(voice_users, identifiers)
    end

    # Does the bot answer commands in this channel or chat?  With no
    # allow-list it answers everywhere.
    def channel_allowed?(*identifiers)
      channels.empty? || match?(channels, identifiers)
    end

    private

    def normalize(list)
      Set.new(Array(list).map { |v| v.to_s.strip.sub(/\A@/, '').downcase }.reject(&:empty?))
    end

    def match?(set, identifiers)
      identifiers.compact.any? { |i| set.include?(i.to_s.sub(/\A@/, '').downcase) }
    end
  end
end
