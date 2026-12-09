describe ArchiveBotChat::Telegram do
  describe ArchiveBotChat::Telegram::Bot do
    describe '.command_text' do
      def text(t, prefix: '!')
        described_class.command_text(t, prefix: prefix, bot_username: 'ArchiveBot')
      end

      it 'reads bot commands' do
        expect(text('/archive https://example.com/ --no-offsite-links'))
          .to eq('!archive https://example.com/ --no-offsite-links')
        expect(text('/status')).to eq('!status')
        expect(text('/A https://example.com/')).to eq('!a https://example.com/')
      end

      it 'reads commands addressed to this bot and ignores those for others' do
        expect(text('/status@ArchiveBot abc')).to eq('!status abc')
        expect(text('/status@archivebot')).to eq('!status')
        expect(text('/status@OtherBot')).to be_nil
      end

      it 'maps /start to help' do
        expect(text('/start')).to eq('!help')
      end

      it 'reads prefix commands' do
        expect(text('!ao https://example.com/')).to eq('!ao https://example.com/')
        expect(text('.status', prefix: '.')).to eq('!status')
        expect(text('hello')).to be_nil
      end
    end

    it 'round-trips chat targets' do
      expect(described_class.format_target(-1001, 7)).to eq('-1001/7')
      expect(described_class.parse_target('-1001/7')).to eq(['-1001', 7])
      expect(described_class.parse_target('-1001')).to eq(['-1001', nil])
    end

    it 'offers every command in the menu' do
      menu = described_class.menu_commands
      expect(menu.map { |c| c[:command] }).to include('archive', 'archiveonly', 'status', 'abort', 'pending')
      menu.each { |c| expect(c[:command]).to match(/\A[a-z0-9_]{1,32}\z/) }
    end
  end

  class FakeTelegramApi
    attr_reader :sent
    attr_accessor :statuses, :private_chat_fails, :member_lookups

    def initialize
      @sent = []
      @statuses = {}
      @member_lookups = 0
    end

    def send_message(**params)
      if private_chat_fails && params[:chat_id].to_i.positive?
        raise ArchiveBotChat::Telegram::Api::Error.new('Forbidden: bot was blocked by the user', 403)
      end

      @sent << params
    end

    def get_chat_member(chat_id:, user_id:)
      @member_lookups += 1
      { 'status' => statuses.fetch(user_id, 'member') }
    end
  end

  describe ArchiveBotChat::Telegram::Access do
    let(:api) { FakeTelegramApi.new }
    let(:policy) { ArchiveBotChat::AccessPolicy.new(op_users: %w(@carol), voice_users: %w(42)) }
    let(:access) { described_class.new(policy, api: api) }
    let(:group) { { 'id' => -100, 'type' => 'supergroup' } }

    it 'makes group owners and administrators operators' do
      api.statuses = { 1 => 'creator', 2 => 'administrator', 3 => 'member' }

      expect(access.op?({ 'id' => 1 }, group)).to be(true)
      expect(access.op?({ 'id' => 2 }, group)).to be(true)
      expect(access.op?({ 'id' => 3 }, group)).to be(false)
    end

    it 'caches administrator lookups' do
      2.times { access.op?({ 'id' => 3 }, group) }
      expect(api.member_lookups).to eq(1)
    end

    it 'honours the user lists' do
      expect(access.op?({ 'id' => 9, 'username' => 'Carol' }, group)).to be(true)
      expect(access.voiced?({ 'id' => 42 }, group)).to be(true)
      expect(access.voiced?({ 'id' => 43 }, group)).to be(false)
    end

    it 'grants nothing in private chats beyond the lists' do
      expect(access.voiced?({ 'id' => 5 }, { 'id' => 5, 'type' => 'private' })).to be(false)
      expect(api.member_lookups).to eq(0)
    end
  end

  describe ArchiveBotChat::Telegram::MessageContext do
    let(:api) { FakeTelegramApi.new }
    let(:message) do
      { 'message_id' => 10, 'message_thread_id' => 3, 'is_topic_message' => true,
        'from' => { 'id' => 5, 'first_name' => 'Al', 'last_name' => 'Ice' },
        'chat' => { 'id' => -100, 'type' => 'supergroup' } }
    end
    let(:ctx) { described_class.new(message: message, api: api, access: double('access')) }

    it 'names the user and the chat topic' do
      expect(ctx.user_name).to eq('Al Ice')
      expect(ctx.channel_name).to eq('telegram:-100/3')
    end

    it 'replies to the command in the same topic' do
      ctx.safe_reply('one')
      ctx.safe_reply('two')
      ctx.flush

      expect(api.sent).to eq([{ chat_id: -100, text: "one\ntwo", message_thread_id: 3, reply_to_message_id: 10 }])
    end

    it 'sends private output to the user, or to the group if it cannot' do
      ctx.user.safe_send('secret')
      ctx.flush
      expect(api.sent).to eq([{ chat_id: 5, text: 'secret' }])

      api.sent.clear
      api.private_chat_fails = true
      ctx.user.safe_send('secret')
      ctx.flush
      expect(api.sent.map { |s| s[:chat_id] }).to eq([-100])
    end
  end
end
