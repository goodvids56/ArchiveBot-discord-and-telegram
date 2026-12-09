# Shared code for the Discord and Telegram front-ends of ArchiveBot.
#
# The IRC bot (bot/bot.rb) hands Cinch messages to Brain, which holds all of
# ArchiveBot's command logic.  The chat bots reuse Brain unchanged: each
# platform wraps its incoming message or slash command in a Context that
# offers the small part of Cinch's message API that Brain uses, and every
# command is turned into the same "!command args" text the IRC bot matches.
module ArchiveBotChat
  ROOT = File.expand_path('../../..', __FILE__)
end

require 'redis'

require File.join(ArchiveBotChat::ROOT, 'bot/brain')
require File.join(ArchiveBotChat::ROOT, 'bot/command_patterns')
require File.join(ArchiveBotChat::ROOT, 'lib/finish_notification_router')
require File.join(ArchiveBotChat::ROOT, 'lib/pipeline_collection')

require_relative 'archivebot_chat/text'
require_relative 'archivebot_chat/access_policy'
require_relative 'archivebot_chat/context'
require_relative 'archivebot_chat/commands'
require_relative 'archivebot_chat/command_router'
require_relative 'archivebot_chat/couchdb_client'
require_relative 'archivebot_chat/notifier'
