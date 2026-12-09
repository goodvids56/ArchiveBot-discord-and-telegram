require 'logger'

describe ArchiveBotChat::CommandRouter, :redis do
  let(:brain) { Brain.new(%w(http https ftp), redis, FakeCouchdb.new) }
  let(:router) { described_class.new(brain, logger: Logger.new(nil)) }
  let(:voiced) { FakeContext.new(voice: true) }
  let(:op) { FakeContext.new(op: true, user_name: 'boss') }
  let(:nobody) { FakeContext.new }

  # Runs a command and returns what it said in the channel.
  def run(text, ctx)
    ctx.public_lines.clear
    ctx.private_lines.clear
    expect(router.dispatch(text, ctx)).to be(true)
    ctx.public_lines
  end

  def queue(url, ctx = voiced)
    run("!a #{url}", ctx)
    Job.new(Addressable::URI.parse(url).normalize, redis)
  end

  it 'ignores text that is not a command' do
    expect(router.dispatch('hello there', voiced)).to be(false)
    expect(router.dispatch('!nosuchcommand', voiced)).to be(false)
    expect(voiced.output?).to be(false)
  end

  describe 'archiving' do
    it 'queues a job for a voiced user and records where it came from' do
      lines = run('!a https://example.com/', voiced)
      job = Job.new(Addressable::URI.parse('https://example.com/').normalize, redis)

      expect(lines.first).to eq('Queued https://example.com/.')
      expect(lines).to include("Use !status #{job.ident} for updates, !abort #{job.ident} to abort.")
      expect(redis.hget(job.ident, 'started_by')).to eq('alice')
      expect(redis.hget(job.ident, 'started_in')).to eq('discord:42')
      expect(redis.lrange('pending', 0, -1)).to eq([job.ident])
      expect(redis.smembers(job.ignore_patterns_set_key)).to include('global-pattern', 'video-pattern')
    end

    it 'queues !ao jobs without recursion' do
      lines = run('!archiveonly https://example.com/page', voiced)

      expect(lines.first).to eq('Queued https://example.com/page for archival without recursion.')
      expect(redis.llen('pending-ao')).to eq(1)
    end

    it 'applies job options' do
      lines = run('!a https://example.com/ --ignore-sets=blogs --explain="closing soon" --concurrency=2', voiced)
      job = Job.new(Addressable::URI.parse('https://example.com/').normalize, redis)

      expect(lines).to include(%Q{Added note "closing soon" to job #{job.ident}.})
      expect(lines).to include("Job #{job.ident} set to use 2 workers.")
      expect(redis.smembers(job.ignore_patterns_set_key)).to include('b1', 'b2')
    end

    it 'refuses users without rights' do
      lines = run('!a https://example.com/', nobody)

      expect(lines.first).to start_with('Sorry, only channel operators or voiced users')
      expect(redis.llen('pending')).to eq(0)
    end

    it 'keeps !a < FILE for operators' do
      run('!a < https://example.com/urls.txt', voiced)
      expect(redis.llen('pending')).to eq(0)

      lines = run('!a < https://example.com/urls.txt', op)
      expect(lines.first).to eq('Queued URLs in https://example.com/urls.txt.')
    end

    it 'reports unknown options' do
      lines = run('!a https://example.com/ --bogus', voiced)
      expect(lines.first).to start_with("Sorry, I can't parse that.")
    end

    it 'rejects unsupported schemes' do
      lines = run('!a gopher://example.com/', voiced)
      expect(lines.first).to eq('Sorry, I can only handle http, https, ftp.')
    end
  end

  describe 'job commands' do
    let!(:job) { queue('https://example.com/') }

    it 'reports job status' do
      lines = run("!status #{job.ident}", nobody)
      expect(lines.first).to start_with("Job #{job.ident} <https://example.com/>. Started by alice. In queue.")
    end

    it 'reports unknown jobs' do
      expect(run('!status zzzzzz', nobody)).to eq(["Sorry, I don't know anything about zzzzzz."])
    end

    it 'summarizes the queue' do
      expect(run('!status', nobody).first).to start_with('Job status: 0 completed')
    end

    it 'aborts jobs' do
      expect(run("!abort #{job.ident}", voiced)).to eq(['Initiated abort for https://example.com/.'])
      expect(redis.hget(job.ident, 'abort_requested')).to eq('true')
    end

    it 'adds and removes ignore patterns' do
      run("!ig #{job.ident} foo\\.bar", voiced)
      expect(redis.smembers(job.ignore_patterns_set_key)).to include('foo\\.bar')

      run("!unig #{job.ident} foo\\.bar", voiced)
      expect(redis.smembers(job.ignore_patterns_set_key)).not_to include('foo\\.bar')
    end

    it 'sets delay and concurrency' do
      expect(run("!d #{job.ident} 100 200", voiced)).to eq(["Inter-request delay for job #{job.ident} set to [100, 200] ms."])
      expect(run("!con #{job.ident} 4", voiced)).to eq(["Job #{job.ident} set to use 4 workers."])
    end

    it 'toggles ignore reports' do
      expect(run("!igrep #{job.ident} on", voiced)).to eq(["Showing ignore pattern reports for job #{job.ident}."])
      expect(run("!igoff #{job.ident}", voiced)).to eq(["Suppressing ignore pattern reports for job #{job.ident}."])
    end

    it 'adds notes' do
      expect(run("!reason #{job.ident} because", voiced)).to eq([%Q{Added note "because" to job #{job.ident}.}])
    end

    it 'says when a job is on no pipeline' do
      expect(run("!whereis #{job.ident}", nobody)).to eq(["Job #{job.ident} is not on a pipeline."])
    end

    it 'lists pending jobs privately' do
      run('!pending', nobody)
      expect(nobody.public_lines).to be_empty
      expect(nobody.private_lines).to eq(['1 pending jobs:', "1. https://example.com/ (#{job.ident})"])
    end

    it 'lets only operators expire jobs' do
      # As on IRC, voiced users get no answer.
      expect(run("!expire #{job.ident}", voiced)).to eq([])

      expect(run("!expire #{job.ident}", op)).to eq(["Job #{job.ident} does not yet have an expiry timer."])
    end
  end

  it 'shows help' do
    expect(run('!help', nobody).first).to start_with('ArchiveBot commands')
  end

  it 'turns errors into an apology instead of crashing' do
    allow(brain).to receive(:request_summary).and_raise(Redis::CannotConnectError)

    expect(run('!status', nobody)).to eq(['Sorry, something went wrong while running that command.'])
    expect(Thread.current[:batch_mode]).to be(false)
  end
end
