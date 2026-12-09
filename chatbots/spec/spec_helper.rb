$VERBOSE = nil # silence the trollop rename notice

require_relative '../lib/archivebot_chat'
require_relative '../lib/archivebot_chat/discord/bot'
require_relative '../lib/archivebot_chat/telegram/bot'

# Specs that touch Redis use database 15 of TEST_REDIS_URL's server and flush
# it before each example.  They are skipped when no Redis is reachable.
TEST_REDIS_URL = ENV['TEST_REDIS_URL'] || 'redis://localhost:6379/15'

module RedisHelper
  def self.available?
    return @available if defined?(@available)

    @available = begin
      Redis.new(url: TEST_REDIS_URL).ping == 'PONG'
    rescue StandardError
      false
    end
  end

  def redis
    @redis ||= Redis.new(url: TEST_REDIS_URL)
  end
end

# A context like the ones the platforms build, with fixed rights.
class FakeContext < ArchiveBotChat::Context
  attr_accessor :user_name, :channel_name, :op, :voice
  attr_reader :delivered

  def initialize(user_name: 'alice', channel_name: 'discord:42', op: false, voice: false)
    super()
    @user_name = user_name
    @channel_name = channel_name
    @op = op
    @voice = voice
    @delivered = []
  end

  def op?
    op
  end

  def voiced?
    op || voice
  end

  def deliver(public_lines, private_lines)
    @delivered << [public_lines, private_lines]
  end
end

# Stands in for CouchDB.
class FakeCouchdb
  IGNORE_SETS = { 'global' => ['global-pattern'], 'badvideos' => ['video-pattern'], 'blogs' => %w(b1 b2) }.freeze

  def resolve_ignore_sets(names)
    names.flat_map { |n| (IGNORE_SETS[n] || []).map { |p| [n, p] } }
  end

  def user_agent_for_alias(name)
    'Mozilla/5.0 (Test)' if name == 'firefox'
  end
end

RSpec.configure do |c|
  c.include RedisHelper

  c.before(:each, :redis) do
    skip "no Redis at #{TEST_REDIS_URL}" unless RedisHelper.available?
    redis.flushdb
  end
end
