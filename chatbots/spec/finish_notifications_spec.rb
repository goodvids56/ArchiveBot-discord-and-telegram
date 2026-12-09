require 'json'
require 'logger'

describe FinishNotificationRouter, :redis do
  def push(started_in, url, aborted: false)
    doc = { 'started_by' => 'alice', 'started_in' => started_in, 'url' => url, 'aborted' => aborted }
    redis.rpush('finish_notifications', JSON.generate(doc))
  end

  it 'gives each platform only the jobs started from it' do
    push('#archivebot', 'http://irc.example/')
    push('discord:42', 'http://discord.example/')
    push('telegram:-1001/7', 'http://telegram.example/')
    redis.rpush('finish_notifications', 'not json')

    expect(described_class.drain(redis, 'discord').map { |i| i['url'] }).to eq(['http://discord.example/'])
    expect(described_class.drain(redis, 'telegram').map { |i| i['url'] }).to eq(['http://telegram.example/'])
    # Anything that isn't recognisably Discord or Telegram stays with IRC,
    # exactly as before.
    expect(redis.lrange('finish_notifications:irc', 0, -1).length).to eq(2)
    expect(described_class.drain(redis, 'irc').map { |i| i['url'] }).to eq(['http://irc.example/'])
    expect(redis.llen('finish_notifications')).to eq(0)
  end

  it 'parses targets' do
    expect(described_class.parse_target('discord:42')).to eq(%w(discord 42))
    expect(described_class.parse_target('telegram:-1001/7')).to eq(%w(telegram -1001/7))
    expect(described_class.parse_target('#archivebot')).to eq(['irc', '#archivebot'])
    expect(described_class.parse_target(nil)).to eq(['irc', nil])
  end

  describe ArchiveBotChat::Notifier do
    let(:sent) { [] }
    let(:notifier) do
      ArchiveBotChat::Notifier.new(platform: 'discord', redis: redis, announce_targets: %w(99),
                                   logger: Logger.new(nil), send: ->(target, lines) { sent << [target, lines] })
    end

    it 'announces finished and aborted jobs where they were started' do
      push('discord:42', 'http://a.example/')
      push('discord:42', 'http://b.example/', aborted: true)
      push('telegram:5', 'http://c.example/')

      notifier.announce_completions

      expect(sent).to eq([['42', ['alice: Your job for http://a.example/ has finished.',
                                  'alice: Your job for http://b.example/ was aborted.']]])
      expect(redis.llen('finish_notifications:telegram')).to eq(1)
    end

    it 'announces pipelines connecting and disconnecting' do
      notifier.announce_pipeline_changes
      expect(sent).to be_empty

      redis.hset('pipeline:abc', 'id', 'pipeline:abc')
      redis.hset('pipeline:abc', 'nickname', 'box')
      redis.hset('pipeline:abc', 'version', '20240101.01')
      notifier.announce_pipeline_changes
      expect(sent).to eq([['99', ['Pipeline "box" (pipeline:abc, version 20240101.01) connected.']]])

      sent.clear
      redis.del('pipeline:abc')
      notifier.announce_pipeline_changes
      expect(sent).to eq([['99', ['Pipeline "box" (pipeline:abc) disconnected.']]])
    end
  end
end
