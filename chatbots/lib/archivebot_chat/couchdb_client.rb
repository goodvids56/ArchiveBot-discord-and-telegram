require 'json'
require 'net/http'
require 'uri'

module ArchiveBotChat
  ##
  # The two CouchDB lookups Brain needs (ignore sets and user-agent aliases),
  # done with Net::HTTP.
  #
  # The IRC bot uses lib/couchdb.rb, which depends on the analysand gem and an
  # old Celluloid that do not install on current Ruby.  This class answers the
  # same calls against the same design documents (db/design_docs).
  class CouchdbClient
    class Error < StandardError; end

    def initialize(url, credentials = nil, timeout: 10)
      @base = URI(url.to_s.end_with?('/') ? url.to_s : "#{url}/")
      @username, @password = credentials.split(':', 2) if credentials
      @timeout = timeout
    end

    # Returns [[set_name, pattern], ...] for the named ignore sets.
    def resolve_ignore_sets(names)
      rows = view('ignore_patterns', 'by_name', keys: Array(names))
      rows.map { |r| [r['key'], r['value']] }
    end

    # Returns the user-agent string for an alias, or nil.
    def user_agent_for_alias(ua_alias)
      rows = view('user_agents', 'by_alias', key: ua_alias)
      rows.map { |r| r['value'] }.first
    end

    private

    def view(design, name, key: nil, keys: nil)
      uri = @base + "_design/#{design}/_view/#{name}"

      request = if keys
                  Net::HTTP::Post.new(uri).tap do |r|
                    r['Content-Type'] = 'application/json'
                    r.body = JSON.generate(keys: keys)
                  end
                else
                  uri.query = URI.encode_www_form(key: JSON.generate(key))
                  Net::HTTP::Get.new(uri)
                end

      request['Accept'] = 'application/json'
      request.basic_auth(@username, @password) if @username

      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                                                     open_timeout: @timeout, read_timeout: @timeout) do |http|
        http.request(request)
      end

      unless response.is_a?(Net::HTTPSuccess)
        raise Error, "CouchDB view #{design}/#{name} returned HTTP #{response.code}"
      end

      JSON.parse(response.body).fetch('rows', [])
    end
  end
end
