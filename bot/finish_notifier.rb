require 'cinch'
require 'json'

require File.expand_path('../finish_message_generation', __FILE__)
require File.expand_path('../../lib/finish_notification_router', __FILE__)

##
# Sends messages to tell people when their jobs have finished.
#
# Output
# ------
#
# ArchiveBot users receive messages like this:
#
#   someone: Your job for http://www.example.com has finished.
#   someone: n of your jobs have finished.
#
# For aborted jobs, the messages are similar:
#
#   someone: Your job for http://www.example.com was aborted.
#   someone: n of your jobs were aborted.
# 
# We coalesce messages to avoid flooding channels with notifications.
#
# Theory of operation
# -------------------
#
# On abort or completion, the Seesaw pipeline inserts a JSON document into the
# finish_notifications list.
#
# This JSON document is the same JSON document that is uploaded with the WARC.
# This JSON document tells us, among other things:
#
# 1. who started the job
# 2. the URL
# 3. whether the job finished with an abort or complete
#
# Every CYCLE seconds, CompletionNotifier pops each document out of the list,
# analyzes it, and builds up a set of messages to send.
#
# The Discord and Telegram bots read the same list, so documents are first
# sorted by platform (see FinishNotificationRouter) and this notifier only
# announces jobs that were started from IRC.
class FinishNotifier
  include Cinch::Plugin
  include FinishMessageGeneration

  CYCLE = 30  # seconds

  timer CYCLE, method: :announce_completions

  def announce_completions
    latest = get_latest_completions(config[:redis])
    return if latest.empty?
    
    latest.each do |channel, msgs|
      msgs.each { |msg| Channel(channel).send(msg) }
    end
  end

  private

  def get_latest_completions(redis)
    infos = FinishNotificationRouter.drain(redis, 'irc')

    generate_messages(infos)
  end
end
