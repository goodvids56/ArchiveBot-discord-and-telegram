describe ArchiveBotChat::Discord do
  describe ArchiveBotChat::Discord::Bot do
    describe '.command_text' do
      def text(content, prefix: '!')
        described_class.command_text(content, prefix: prefix, bot_id: 1234)
      end

      it 'reads prefix commands' do
        expect(text('!a https://example.com/')).to eq('!a https://example.com/')
        expect(text('  !status  ')).to eq('!status')
      end

      it 'supports other prefixes' do
        expect(text('ab!status abc', prefix: 'ab!')).to eq('!status abc')
        expect(text('!status', prefix: 'ab!')).to be_nil
      end

      it 'treats a mention of the bot as a prefix' do
        expect(text('<@1234> status')).to eq('!status')
        expect(text('<@!1234> !pending')).to eq('!pending')
        expect(text('<@999> status')).to be_nil
      end

      it 'ignores other messages' do
        expect(text('hello')).to be_nil
      end
    end

    describe '.command_payload' do
      let(:payloads) { ArchiveBotChat::Commands::ALL.map { |c| described_class.command_payload(c) } }

      it 'gives every command a valid name and description' do
        payloads.each do |p|
          expect(p[:name]).to match(/\A[-_a-z0-9]{1,32}\z/)
          expect(p[:description].length).to be_between(1, 100)

          p[:options].each do |o|
            expect(o[:name]).to match(/\A[-_a-z0-9]{1,32}\z/)
            expect(o[:description].length).to be_between(1, 100)
          end
        end
      end

      it 'lists required options first, as Discord requires' do
        payloads.each do |p|
          required = p[:options].map { |o| o[:required] }
          expect(required).to eq(required.sort_by { |r| r ? 0 : 1 })
        end
      end

      it 'describes option types and limits' do
        delay = payloads.find { |p| p[:name] == 'delay' }
        expect(delay[:options].map { |o| o[:type] }).to eq([3, 4, 4])
        expect(delay[:options][1][:min_value]).to eq(0)

        mode = payloads.find { |p| p[:name] == 'ignorereports' }[:options].last
        expect(mode[:choices]).to eq([{ name: 'on', value: 'on' }, { name: 'off', value: 'off' }])
      end
    end
  end

  describe ArchiveBotChat::Discord::Access do
    Role = Struct.new(:id, :name)

    class FakeMember
      attr_reader :id, :username, :roles

      def initialize(id: 1, username: 'alice', roles: [], perms: [])
        @id = id
        @username = username
        @roles = roles
        @perms = perms
      end

      def permission?(perm)
        @perms.include?(perm)
      end
    end

    let(:policy) { ArchiveBotChat::AccessPolicy.new(op_users: %w(777), voice_users: %w(bob)) }
    let(:access) { described_class.new(policy, op_roles: %w(Admins), voice_roles: %w(archivists 555)) }

    it 'makes server administrators operators' do
      expect(access.op?(FakeMember.new(perms: [:manage_server]), true)).to be(true)
      expect(access.op?(FakeMember.new(perms: [:administrator]), true)).to be(true)
    end

    it 'matches roles by name (case-insensitively) or ID' do
      expect(access.op?(FakeMember.new(roles: [Role.new(1, 'admins')]), true)).to be(true)
      expect(access.voiced?(FakeMember.new(roles: [Role.new(2, 'Archivists')]), true)).to be(true)
      expect(access.voiced?(FakeMember.new(roles: [Role.new(555, 'whatever')]), true)).to be(true)
      expect(access.voiced?(FakeMember.new(roles: [Role.new(3, 'members')]), true)).to be(false)
    end

    it 'honours the user lists everywhere, including DMs' do
      expect(access.op?(FakeMember.new(id: 777), false)).to be(true)
      expect(access.voiced?(FakeMember.new(username: 'Bob'), false)).to be(true)
    end

    it 'ignores roles and permissions in DMs' do
      expect(access.op?(FakeMember.new(perms: [:administrator]), false)).to be(false)
      expect(access.voiced?(FakeMember.new(roles: [Role.new(2, 'archivists')]), false)).to be(false)
    end
  end

  describe ArchiveBotChat::Discord::InteractionContext do
    let(:event) { double('event', user: double(id: 1, username: 'alice'), server_id: 5, channel_id: 42) }
    let(:access) { double('access') }

    it 'replaces the deferred response, then sends follow-ups' do
      ctx = described_class.new(event: event, access: access, ephemeral: false)
      ctx.safe_reply('x' * 1500)
      ctx.safe_reply('y' * 1500)
      ctx.user.safe_send('private')

      expect(event).to receive(:edit_response).with(content: 'x' * 1500, allowed_mentions: { parse: [] })
      expect(event).to receive(:send_message).with(content: 'y' * 1500, allowed_mentions: { parse: [] }, ephemeral: false)
      expect(event).to receive(:send_message).with(content: 'private', allowed_mentions: { parse: [] }, ephemeral: true)
      ctx.flush

      expect(ctx.channel_name).to eq('discord:42')
      expect(ctx.user_name).to eq('alice')
    end

    it 'says Done. when a command has no output' do
      ctx = described_class.new(event: event, access: access, ephemeral: true)
      expect(event).to receive(:edit_response).with(content: 'Done.', allowed_mentions: { parse: [] })
      ctx.flush
    end
  end
end
