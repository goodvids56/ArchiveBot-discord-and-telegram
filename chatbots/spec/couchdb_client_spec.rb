require 'socket'

describe ArchiveBotChat::CouchdbClient do
  # A one-request-at-a-time HTTP server that records requests and answers
  # with canned CouchDB view rows.
  let(:requests) { [] }
  let(:server) { TCPServer.new('127.0.0.1', 0) }
  let(:rows) { [] }

  before do
    @thread = Thread.new do
      loop do
        client = server.accept
        request_line = client.gets
        headers = {}
        while (line = client.gets) && line != "\r\n"
          k, v = line.split(':', 2)
          headers[k.downcase] = v.strip
        end
        body = client.read(headers['content-length'].to_i) if headers['content-length']
        requests << { line: request_line, headers: headers, body: body }

        payload = JSON.generate(rows: rows)
        client.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: #{payload.bytesize}\r\n" \
                     "Connection: close\r\n\r\n#{payload}")
        client.close
      end
    end
  end

  after { @thread.kill }

  let(:client) { described_class.new("http://127.0.0.1:#{server.addr[1]}/archivebot", 'user:pass') }

  it 'resolves ignore sets with a POSTed keys list' do
    rows.replace([{ 'key' => 'blogs', 'value' => 'p1' }, { 'key' => 'blogs', 'value' => 'p2' }])

    expect(client.resolve_ignore_sets(%w(blogs))).to eq([%w(blogs p1), %w(blogs p2)])
    expect(requests.first[:line]).to start_with('POST /archivebot/_design/ignore_patterns/_view/by_name ')
    expect(JSON.parse(requests.first[:body])).to eq('keys' => ['blogs'])
    expect(requests.first[:headers]['authorization']).to eq("Basic #{['user:pass'].pack('m0')}")
  end

  it 'looks up user agents by alias' do
    rows.replace([{ 'key' => 'firefox', 'value' => 'Mozilla/5.0' }])

    expect(client.user_agent_for_alias('firefox')).to eq('Mozilla/5.0')
    expect(requests.first[:line]).to start_with('GET /archivebot/_design/user_agents/_view/by_alias?key=%22firefox%22 ')
  end
end
