# Country outlines for the 📊 Stats map: lib/geo/world_110m.json, { "TW" => "M… path", … } in an
# equirectangular view 360 wide (longitude +180) and 144 high (84°N to 60°S, Antarctica left out).
# Made from Natural Earth's 1:110m Admin 0 countries (public domain, naturalearthdata.com), its
# coordinates rounded to 0.1°: small countries (Singapore, Hong Kong…) are too small to have a shape.
class WorldMap
  FILE = Rails.root.join("lib/geo/world_110m.json")
  WIDTH = 360
  HEIGHT = 144

  def self.paths = @paths ||= JSON.parse(FILE.read).freeze
end
