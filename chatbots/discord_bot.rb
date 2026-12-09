# ArchiveBot for Discord.  See chatbots/README.md.
#
#   DISCORD_TOKEN=... bundle exec ruby discord_bot.rb --voice-roles Archivists
require_relative 'lib/archivebot_chat'
require_relative 'lib/archivebot_chat/cli'
require_relative 'lib/archivebot_chat/discord/bot'

opts = Trollop.options do
  banner 'ArchiveBot for Discord'
  opt :token, 'Bot token (or set DISCORD_TOKEN)', type: String, default: ENV['DISCORD_TOKEN']
  ArchiveBotChat::CLI.common_options(self)
  opt :op_roles, 'Comma-separated role names or IDs treated as operators', type: String
  opt :voice_roles, 'Comma-separated role names or IDs allowed to manage jobs', type: String
  opt :guilds, 'Register slash commands on these comma-separated server IDs only (instant) ' \
               'instead of globally', type: String
  opt :announce, 'Comma-separated channel IDs for pipeline connect/disconnect announcements', type: String
  opt :no_slash_commands, 'Do not register slash commands on startup'
  opt :no_message_content, 'Do not request the privileged Message Content intent ' \
                           '(prefix commands then only work in DMs and when the bot is mentioned)'
end

Trollop.die :token, 'is required (or set DISCORD_TOKEN)' if opts[:token].to_s.empty?

list = ArchiveBotChat::Text.method(:list)
logger = ArchiveBotChat::CLI.logger
redis = ArchiveBotChat::CLI.redis(opts)
access = ArchiveBotChat::Discord::Access.new(ArchiveBotChat::CLI.policy(opts),
                                             op_roles: list.(opts[:op_roles]),
                                             voice_roles: list.(opts[:voice_roles]))

ArchiveBotChat::Discord::Bot.new(
  token: opts[:token],
  brain: ArchiveBotChat::CLI.brain(opts, redis),
  redis: redis,
  access: access,
  prefix: opts[:prefix],
  message_content: !opts[:no_message_content],
  register_commands: !opts[:no_slash_commands],
  guild_ids: list.(opts[:guilds]),
  announce_channels: list.(opts[:announce]),
  logger: logger
).run
