// Expose jQuery globally before any other module (or js.erb response) needs it.
import jQuery from "jquery"
window.$ = window.jQuery = jQuery
export default jQuery
