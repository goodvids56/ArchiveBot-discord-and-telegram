# ArchiveBot for Telegram.  See chatbots/README.md.
#
#   TELEGRAM_TOKEN=... bundle exec ruby telegram_bot.rb --voice-users alice,123456789
require_relative 'lib/archivebot_chat'
require_relative 'lib/archivebot_chat/cli'
require_relative 'lib/archivebot_chat/telegram/bot'

opts = Trollop.options do
  banner 'ArchiveBot for Telegram'
  opt :token, 'Bot token from @BotFather (or set TELEGRAM_TOKEN)', type: String, default: ENV['TELEGRAM_TOKEN']
  ArchiveBotChat::CLI.common_options(self)
  opt :announce, 'Comma-separated chat IDs for pipeline connect/disconnect announcements', type: String
  opt :no_command_menu, 'Do not set the Telegram command menu on startup'
end

Trollop.die :token, 'is required (or set TELEGRAM_TOKEN)' if opts[:token].to_s.empty?

logger = ArchiveBotChat::CLI.logger
redis = ArchiveBotChat::CLI.redis(opts)
api = ArchiveBotChat::Telegram::Api.new(opts[:token])
access = ArchiveBotChat::Telegram::Access.new(ArchiveBotChat::CLI.policy(opts), api: api)

ArchiveBotChat::Telegram::Bot.new(
  api: api,
  brain: ArchiveBotChat::CLI.brain(opts, redis),
  redis: redis,
  access: access,
  prefix: opts[:prefix],
  set_commands: !opts[:no_command_menu],
  announce_chats: ArchiveBotChat::Text.list(opts[:announce]),
  logger: logger
).run
