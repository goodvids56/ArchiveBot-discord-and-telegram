require 'logger'

require File.join(ArchiveBotChat::ROOT, 'bot/finish_message_generation')

module ArchiveBotChat
  ##
  # Background announcements, the chat-bot counterpart of the IRC bot's
  # FinishNotifier and PipelineNotifier plugins.
  #
  # Every CYCLE seconds it:
  #
  # * tells users when jobs they started from this platform have finished or
  #   been aborted, in the channel or chat they started them from;
  # * announces pipelines connecting and disconnecting in the configured
  #   announcement channels, if any.
  #
  # send is called as send.(target_id, lines) where target_id is a platform
  # channel or chat ID (the part after "discord:" / "telegram:").
  class Notifier
    include FinishMessageGeneration

    CYCLE = 30 # seconds

    attr_reader :platform, :redis, :announce_targets, :logger

    def initialize(platform:, redis:, send:, announce_targets: [], logger: Logger.new($stderr), cycle: CYCLE)
      @platform = platform
      @redis = redis
      @send = send
      @announce_targets = announce_targets
      @logger = logger
      @cycle = cycle
      @known_pipelines = nil
    end

    def start
      @thread ||= Thread.new do
        loop do
          tick
          sleep @cycle
        end
      end
    end

    def stop
      @thread&.kill
      @thread = nil
    end

    def tick
      announce_completions
      announce_pipeline_changes
    rescue StandardError => e
      logger.error("#{platform} notifier: #{e.class}: #{e.message}")
    end

    def announce_completions
      infos = FinishNotificationRouter.drain(redis, platform)
      return if infos.empty?

      generate_messages(infos).each do |started_in, msgs|
        _, target = FinishNotificationRouter.parse_target(started_in)
        deliver(target, msgs)
      end
    end

    def announce_pipeline_changes
      current = current_pipelines

      if @known_pipelines.nil?
        # First run: remember what is connected without announcing it all.
        @known_pipelines = current
        return
      end

      msgs = (@known_pipelines - current).map do |p|
        %Q{Pipeline "#{p['nickname']}" (#{p['id']}) disconnected.}
      end

      msgs += (current - @known_pipelines).map do |p|
        %Q{Pipeline "#{p['nickname']}" (#{p['id']}, version #{p['version']}) connected.}
      end

      @known_pipelines = current

      return if msgs.empty?

      announce_targets.each { |target| deliver(target, msgs) }
    end

    private

    def current_pipelines
      PipelineCollection.new(redis).map { |x| x.select { |key, _| %w(id nickname version).include?(key) } }
    end

    def deliver(target, msgs)
      @send.call(target, msgs)
    rescue StandardError => e
      logger.error("#{platform} notifier: could not send to #{target}: #{e.class}: #{e.message}")
    end
  end
end
