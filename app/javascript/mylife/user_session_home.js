
    $('.tr_clone_add_btn').on('ajax:beforeSend', function(event, xhr, settings){
      console.log("ajax:beforeSend event: " + event);
      console.log("ajax:beforeSend xhr: " + xhr);
      console.log("ajax:beforeSend settings: " + settings);
    });
  
    $('.tr_clone_add_btn').on('ajax:success', function(evt, data, status, xhr){
      var $tr = $(this).closest('.tr_clone');
      console.log("ajax:success data: " + data);
      console.log("ajax:success table row: " + $tr);
    });
    $(document).on("ajax:success", '.tr_clone_remove_btn', function(evt, data, status, xhr){
      console.log("ajax:success evt: " + JSON.stringify(evt));
      console.log("ajax:success data: " + JSON.stringify(data));
      console.log("ajax:success status: " + JSON.stringify(status));
      console.log("ajax:success xhr: " + JSON.stringify(xhr));
      $(this).closest('tr').fadeOut().remove();
    });

     /*
      Need to wait for document and turbolinks to load before running code to build
      the chart. 
      https://stackoverflow.com/questions/63948287/bootstrap-5-navbar-align-items-right

      Place actions here that are needed for the initial load of a page.
      Other actioons after the page is loaded will have their own listeners.  
      */
      console.log("user_session_home.js has been loaded")
      window.addEventListener('turbo:load', function () {
       // Use the global variable 'initialPage' to set the current page. Each page
       //that wants to do something needs to set this variable.
       if (window.initialPage === "user_session_home") {
        // Perform actions specific to the user_session_home page
          console.log("user_session_home initialPage has been loaded")
          document.getElementById("show-chart").click();
          console.log("user_session show-chart id has been clicked")
          //document.getElementById("salt-row-for-new-user").click();
          //console.log("user_session salt-row-for-new-user has been clicked")
       } else if (window.initialPage === "review_home") {
        // Perform actions specific to the review_home page
          console.log("review_home initialPage has been loaded")
          document.getElementById("show-chart").click();
          console.log("review_home show-chart id has been clicked")
       } else {
          console.log("check on initialPage has fallen through")
       }
       //unset the variable so it is not inadvertently fired on other pages.
       window.initialPage = ""
      })

     /*
      This block is needed as workaround to turbolinks not always firing its
      load event.  Without this, the eventlistener added above will not work
      consistently, for example when navigating to 'home'
      https://github.com/turbolinks/turbolinks/issues/62 
      if (document.readyState === "interactive") {
        const event = document.createEvent("Event");
        event.initEvent("turbo:load", true, true);
        document.dispatchEvent(event);
      }
      */

// Convenience function to show Bootstrap modals
window.showModal = function(id) {
  new bootstrap.Modal(document.getElementById(id)).show()
}

/*
    $.datetimepicker.setLocale('en'); 
    $('.default_datetimepicker').datetimepicker({
          format: 'Y-m-d H:i:s O',
          lazyInit:true,
          step: 1,
          validateOnBlur:false

    });

*/
/*
  Home page table filter (the "Filter Metrics" list under the table).
  Runs entirely in the browser: each link carries data-table-filter with a
  metric id, 0 for "Show All" or -1 for "Hide All". A link with the
  "checkmark" class means that metric's rows are shown. This replaced an Ajax
  call to duser_metrics/filter_table_rows that only ran the same logic.
*/
document.addEventListener("click", function (event) {
  var link = event.target.closest("a[data-table-filter]");
  if (!link) { return; }
  event.preventDefault();

  var metricId = parseInt(link.dataset.tableFilter, 10);
  var showAll = metricId === 0;
  var hideAll = metricId === -1;
  var filterLinks = document.querySelectorAll("a[data-table-filter]");

  if (showAll) {
    filterLinks.forEach(function (a) { a.classList.add("checkmark"); });
  } else if (hideAll) {
    filterLinks.forEach(function (a) { a.classList.remove("checkmark"); });
  } else {
    link.classList.toggle("checkmark");
  }
  var shown = link.classList.contains("checkmark");

  // Each table row's metric is the selected option of its metric dropdown.
  document.querySelectorAll("tr.tr_clone").forEach(function (row) {
    if (showAll) { row.style.display = "table-row"; return; }
    if (hideAll) { row.style.display = "none"; return; }
    var option = row.querySelector("option:checked");
    if (option && parseInt(option.value, 10) === metricId) {
      row.style.display = shown ? "table-row" : "none";
    }
  });
});
