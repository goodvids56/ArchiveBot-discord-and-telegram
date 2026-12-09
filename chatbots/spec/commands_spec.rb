describe ArchiveBotChat::Commands do
  let(:router) { ArchiveBotChat::CommandRouter.new(double('brain', url_pattern: %r{(?:http|https|ftp)://.+})) }

  SAMPLE_VALUES = {
    'url' => 'https://example.com/', 'options' => '--explain="closing down"', 'target' => 'abc123',
    'job' => 'abc123', 'pattern' => '^https?://example\.com/forum/', 'sets' => 'blogs,forums', 'mode' => 'on',
    'min' => 250, 'max' => 375, 'level' => 3, 'note' => 'site is closing'
  }.freeze

  described_class::ALL.each do |command|
    it "turns /#{command.name} into a command the router accepts" do
      values = command.options.each_with_object({}) { |o, h| h[o.name] = SAMPLE_VALUES[o.name] if SAMPLE_VALUES.key?(o.name) }
      text = command.to_text(values)

      expect(text).to start_with('!')
      expect(router.command?(text)).to be(true), "#{text.inspect} was not recognized"
    end

    it "accepts the usage line of #{command.name}" do
      expect(command.usage).to start_with(command.name)
    end
  end

  it 'builds archive commands with options' do
    text = described_class.find('archive').to_text('url' => 'https://example.com/', 'options' => '--no-offsite-links')
    expect(text).to eq('!archive https://example.com/ --no-offsite-links')
  end

  it 'builds archive-from-file commands' do
    text = described_class.find('archiveonly').to_text('url' => 'https://example.com/urls.txt', 'url_file' => true)
    expect(text).to eq('!archiveonly < https://example.com/urls.txt')
  end

  it 'builds a bare status command' do
    expect(described_class.find('status').to_text({})).to eq('!status')
  end

  it 'returns nil when a required value is missing' do
    expect(described_class.find('abort').to_text({})).to be_nil
    expect(described_class.find('abort').to_text('job' => '  ')).to be_nil
  end

  it 'collapses newlines in values so commands stay on one line' do
    expect(described_class.find('explain').to_text('job' => 'abc', 'note' => "a\nb")).to eq('!explain abc a b')
  end

  it 'lists every command with the given prefix in its help' do
    lines = described_class.help_lines(prefix: '?')
    expect(lines.join("\n")).to include('?archive URL', '?a', '?status', '?pending')
  end
end
