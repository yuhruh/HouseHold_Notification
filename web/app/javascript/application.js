// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import { Turbo } from "@hotwired/turbo-rails"
import "controllers"

// The thin bar at the top shows after 0.15 s instead of 0.5 s: from Taiwan a page takes ~0.3-0.5 s,
// so with the default it never showed and a tapped tab or link looked like nothing happened
Turbo.config.drive.progressBarDelay = 150
