##
# Routes job-finish notifications to the chat platform a job was started from.
#
# The pipeline pushes one JSON document per finished or aborted job onto the
# finish_notifications list (see pipeline/archivebot/control.py).  When only
# the IRC bot existed, it popped that list directly.  Now that ArchiveBot can
# also be driven from Discord and Telegram, several bots may read the list at
# once, and each must see only the jobs started from its own platform.
#
# Jobs record where they were started in started_in:
#
#   "#archivebot"            IRC channel
#   "discord:<channel id>"   Discord channel
#   "telegram:<chat id>"     Telegram chat
#
# Every bot calls FinishNotificationRouter.drain(redis, platform).  That first
# moves each document from finish_notifications onto a per-platform list
# (finish_notifications:irc, finish_notifications:discord, ...) in one atomic
# Lua script, then pops that bot's own list.  Whichever bot runs the script,
# no document is lost or delivered twice.
module FinishNotificationRouter
  SOURCE_KEY = 'finish_notifications'.freeze
  PLATFORMS = %w(irc discord telegram).freeze

  # KEYS[1] is the source list; KEYS[2..] are the per-platform lists, in the
  # order of PLATFORMS.  ARGV holds the platform names in the same order.
  SCRIPT = <<-LUA.freeze
    local targets = {}
    for i, name in ipairs(ARGV) do
      targets[name] = KEYS[i + 1]
    end

    local moved = 0
    while true do
      local item = redis.call('lpop', KEYS[1])
      if not item then break end

      local platform = 'irc'
      local ok, doc = pcall(cjson.decode, item)
      if ok and type(doc) == 'table' and type(doc['started_in']) == 'string' then
        local prefix = string.match(doc['started_in'], '^(%a+):')
        if prefix and targets[prefix] then
          platform = prefix
        end
      end

      redis.call('rpush', targets[platform], item)
      moved = moved + 1
    end

    return moved
  LUA

  module_function

  def platform_key(platform)
    "#{SOURCE_KEY}:#{platform}"
  end

  # Moves pending documents from the shared list onto per-platform lists.
  # Returns the number of documents moved.
  def route(redis)
    keys = [SOURCE_KEY] + PLATFORMS.map { |p| platform_key(p) }
    redis.eval(SCRIPT, keys, PLATFORMS)
  end

  # Routes pending documents, then pops and returns (as parsed JSON hashes)
  # every document addressed to the given platform.
  def drain(redis, platform)
    raise ArgumentError, "unknown platform #{platform}" unless PLATFORMS.include?(platform)

    route(redis)

    infos = []
    key = platform_key(platform)

    loop do
      data = redis.lpop(key)
      break unless data

      begin
        infos << JSON.parse(data)
      rescue JSON::ParserError
        # A malformed document can't be announced anywhere; drop it.
      end
    end

    infos
  end

  # Splits a started_in value into [platform, target].  For IRC the target is
  # the channel name itself.
  def parse_target(started_in)
    if started_in.is_a?(String) && (md = started_in.match(/\A([a-z]+):(.+)\z/)) &&
       PLATFORMS.include?(md[1]) && md[1] != 'irc'
      [md[1], md[2]]
    else
      ['irc', started_in]
    end
  end
end
