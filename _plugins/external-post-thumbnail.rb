# Blog cards: for a post that links out (`redirect:`) and has no `thumbnail:`,
# use the article's own preview image (its og:image / twitter:image tag).
# Runs at build time. If the page cannot be reached, the card shows its icon instead.
require 'net/http'
require 'uri'

module ExternalPostThumbnail
  TIMEOUT = 10 # seconds per request
  META = /<meta\s[^>]*(?:property|name)=["'](?:og:image|twitter:image)["'][^>]*>/i
  CONTENT = /content=["']([^"']+)["']/i

  def self.fetch(url, redirects = 3)
    uri = URI.parse(url)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                    open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      res = http.get(uri.request_uri, 'User-Agent' => 'Mozilla/5.0 (Jekyll site build)')
      if res.is_a?(Net::HTTPRedirection) && redirects > 0
        return fetch(URI.join(url, res['location']).to_s, redirects - 1)
      end
      res.is_a?(Net::HTTPSuccess) ? res.body : nil
    end
  end

  def self.image_for(url)
    html = fetch(url)
    return nil unless html
    tag = html[META] or return nil
    src = tag[CONTENT, 1] or return nil
    URI.join(url, src.gsub('&amp;', '&')).to_s
  rescue StandardError => e
    Jekyll.logger.warn 'Blog thumbnail:', "#{url} (#{e.class}: #{e.message})"
    nil
  end
end

Jekyll::Hooks.register :site, :post_read do |site|
  cache = Jekyll::Cache.new('ExternalPostThumbnail')
  site.posts.docs.each do |post|
    url = post.data['redirect']
    next if post.data['thumbnail'] || !url.to_s.start_with?('http')

    image = cache.key?(url) ? cache[url] : ExternalPostThumbnail.image_for(url)
    next unless image

    cache[url] = image # only successes are remembered, so a failed fetch is retried next build
    post.data['thumbnail'] = image
  end
end
