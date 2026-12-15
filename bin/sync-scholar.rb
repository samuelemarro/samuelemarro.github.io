# Run from the repository root with bundle exec ruby bin/sync-scholar.rb
require "json"
require "net/http"
require "nokogiri"
require "yaml"

config = YAML.load_file("_config.yml")
user = config.fetch("scholar_userid")
uri = URI("https://scholar.google.com/citations")
uri.query = URI.encode_www_form(user: user, hl: "en", pagesize: 100, sortby: "pubdate")
response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) do |http|
  http.get(uri.request_uri)
end
response.value
doc = Nokogiri::HTML(response.body)
name = config.values_at("first_name", "middle_name", "last_name").compact.join(" ")
abort "Unexpected Scholar profile" unless doc.at_css("#gsc_prf_in")&.text == name
abort "Incomplete Scholar page" unless doc.at_css("#gsc_bpf_more[disabled]")

papers = doc.css("tr.gsc_a_tr").map do |row|
  link = row.at_css("a.gsc_a_at")
  key = URI.decode_www_form(URI(link["href"]).query).to_h.fetch("citation_for_view")
  id = key.delete_prefix("#{user}:")
  abort "Invalid Scholar record" unless key.start_with?("#{user}:") && id.match?(/\A[\w-]+\z/) && !link.text.strip.empty?
  {
    id: id,
    title: link.text.strip,
    authors: row.at_css(".gs_gray").text.strip,
    year: row.at_css(".gsc_a_y").text.strip
  }
end
abort "Empty or duplicate Scholar records" if papers.empty? || papers.uniq { |p| p[:id] }.size != papers.size

path = "_data/publications.json"
File.write(path, JSON.pretty_generate(papers) + "\n")
