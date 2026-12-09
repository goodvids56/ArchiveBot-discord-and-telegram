describe ArchiveBotChat::Text do
  describe '.chunk' do
    it 'joins short lines into one message' do
      expect(described_class.chunk(%w(a b c), 10)).to eq(["a\nb\nc"])
    end

    it 'starts a new message when the limit would be passed' do
      expect(described_class.chunk(%w(aaaa bbbb cccc), 9)).to eq(["aaaa\nbbbb", 'cccc'])
    end

    it 'splits a line longer than the limit' do
      expect(described_class.chunk(['x' * 25], 10)).to eq(['x' * 10, 'x' * 10, 'x' * 5])
    end

    it 'returns nothing for no lines' do
      expect(described_class.chunk([], 10)).to eq([])
    end
  end

  describe '.list' do
    it 'splits, strips and drops empty entries' do
      expect(described_class.list(' a, b,,c ')).to eq(%w(a b c))
      expect(described_class.list(nil)).to eq([])
    end
  end
end
