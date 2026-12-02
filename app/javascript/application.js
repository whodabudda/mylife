// Entry point for the build script in your package.json (esbuild -> app/assets/builds)

// jQuery, exposed globally for the *.js.erb responses and page scripts.
// Must be imported first: imports are hoisted, so globals are set in ./jquery.
import "./jquery"

// rails-ujs handles remote: true, data-method and data-confirm.
import Rails from "@rails/ujs"
Rails.start()

// Turbo is loaded for its events (turbo:load), but Turbo Drive is disabled so
// that rails-ujs and the server-rendered *.js.erb responses keep working.
import { Turbo } from "@hotwired/turbo-rails"
Turbo.session.drive = false

import * as ActiveStorage from "@rails/activestorage"
ActiveStorage.start()

// Bootstrap 5, exposed globally for the *.js.erb responses.
import * as bootstrap from "bootstrap/dist/js/bootstrap.bundle.js"
window.bootstrap = bootstrap

// Highcharts v12: modules self-register on import.
import Highcharts from "highcharts"
import "highcharts/modules/exporting"
import "highcharts/highcharts-more"
import "highcharts/modules/dumbbell"
import "highcharts/modules/lollipop"
import "highcharts/modules/broken-axis"
window.Highcharts = Highcharts

// jquery-datetimepicker plugin; used by user_session/update.js.erb and
// duser_metrics/create.js.erb. Attaches to the same bundled jQuery instance.
import "jquery-datetimepicker"

// ActionCable channels
import "./channels"

// App code
import "./mylife"
