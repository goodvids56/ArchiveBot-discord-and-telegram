require 'set'

module ArchiveBotChat
  module Discord
    ##
    # Maps Discord server rank onto ArchiveBot's two IRC levels.
    #
    # Operator (+o): a user listed in --op-users, a member with the
    # Administrator or Manage Server permission, or a member holding one of the
    # --op-roles.
    #
    # Voiced (+v): any operator, a user listed in --voice-users, or a member
    # holding one of the --voice-roles.
    #
    # Roles are given by name or ID.  In direct messages there are no roles,
    # so only the user lists apply.
    class Access
      ADMIN_PERMISSIONS = %i(administrator manage_server).freeze

      attr_reader :policy

      def initialize(policy, op_roles: [], voice_roles: [])
        @policy = policy
        @op_roles = normalize(op_roles)
        @voice_roles = normalize(voice_roles)
      end

      def op?(user, in_server)
        return true if policy.listed_op?(user.id, user.username)
        return false unless in_server

        admin?(user) || role_match?(user, @op_roles)
      end

      def voiced?(user, in_server)
        return true if op?(user, in_server)
        return true if policy.listed_voice?(user.id, user.username)

        in_server && role_match?(user, @voice_roles)
      end

      private

      def normalize(list)
        Set.new(Array(list).map { |r| r.to_s.strip.downcase }.reject(&:empty?))
      end

      def admin?(user)
        return false unless user.respond_to?(:permission?)

        ADMIN_PERMISSIONS.any? { |perm| user.permission?(perm) }
      rescue StandardError
        false
      end

      def role_match?(user, wanted)
        return false if wanted.empty? || !user.respond_to?(:roles)

        Array(user.roles).any? do |role|
          wanted.include?(role.id.to_s) || wanted.include?(role.name.to_s.downcase)
        end
      rescue StandardError
        false
      end
    end
  end
end
