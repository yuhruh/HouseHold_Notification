# The public pages, each in both languages (?lang=), for search engines (PagesController#sitemap)
xml.instruct!
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9", "xmlns:xhtml": "http://www.w3.org/1999/xhtml" do
  @pages.each do |url|
    langs = { "zh-TW" => "#{url}#{url.include?("?") ? "&" : "?"}lang=zh-TW", "en" => "#{url}#{url.include?("?") ? "&" : "?"}lang=en" }
    xml.url do
      xml.loc url
      langs.each { |lang, href| xml.tag! "xhtml:link", rel: "alternate", hreflang: lang, href: }
    end
  end
end
