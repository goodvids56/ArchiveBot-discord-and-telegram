require 'logger'
require 'redis'
require 'trollop'

module ArchiveBotChat
  ##
  # Command-line options shared by discord_bot.rb and telegram_bot.rb, and
  # the objects built from them.
  module CLI
    module_function

    def common_options(parser)
      parser.opt :redis, 'URL of Redis server', default: ENV['REDIS_URL'] || 'redis://localhost:6379/0'
      parser.opt :db, 'URL of CouchDB database', default: ENV['COUCHDB_URL'] || 'http://localhost:5984/archivebot'
      parser.opt :db_credentials, 'Credentials for CouchDB database (USERNAME:PASSWORD)',
                 type: String, default: ENV['COUCHDB_CREDENTIALS']
      parser.opt :schemes, 'Comma-separated list of acceptable URI schemes', default: 'http,https,ftp'
      parser.opt :prefix, 'Prefix for prefix commands', default: '!'
      parser.opt :op_users, 'Comma-separated user IDs or usernames treated as operators', type: String
      parser.opt :voice_users, 'Comma-separated user IDs or usernames allowed to manage jobs', type: String
      parser.opt :channels, 'Only answer commands in these comma-separated channel/chat IDs (default: everywhere)',
                 type: String
    end

    def logger
      Logger.new($stderr).tap { |l| l.progname = 'archivebot' }
    end

    def redis(opts)
      Redis.new(url: opts[:redis])
    end

    def brain(opts, redis)
      couchdb = CouchdbClient.new(opts[:db], opts[:db_credentials])
      Brain.new(Text.list(opts[:schemes]), redis, couchdb)
    end

    def policy(opts)
      AccessPolicy.new(op_users: Text.list(opts[:op_users]),
                       voice_users: Text.list(opts[:voice_users]),
                       channels: Text.list(opts[:channels]))
    end
  end
end
