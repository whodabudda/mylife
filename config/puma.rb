# Puma can serve each request in a thread from an internal thread pool.
# The `threads` method setting takes two numbers: a minimum and maximum.
# Any libraries that use thread pools should be configured to match
# the maximum value specified for Puma. Default is set to 5 threads for minimum
# and maximum; this matches the default thread size of Active Record.
#
max_threads_count = ENV.fetch("RAILS_MAX_THREADS") { 5 }
min_threads_count = ENV.fetch("RAILS_MIN_THREADS") { max_threads_count }
threads min_threads_count, max_threads_count

# Specifies the `worker_timeout` threshold that Puma will use to wait before
# terminating a worker in development environments.
#
worker_timeout 3600 if ENV.fetch("RAILS_ENV", "development") == "development"

# Specifies the `port` that Puma will listen on to receive requests; default is 3000.
# In development the listeners are defined at the bottom of this file instead.
#
port ENV.fetch("PORT") { 3000 } unless ENV.fetch("RAILS_ENV", "development") == "development"

# Specifies the `environment` that Puma will run in.
#
environment ENV.fetch("RAILS_ENV") { "development" }

# Specifies the `pidfile` that Puma will use.
pidfile ENV.fetch("PIDFILE") { "tmp/pids/server.pid" }

# Specifies the number of `workers` to boot in clustered mode.
# Workers are forked web server processes. If using threads and workers together
# the concurrency of the application would be max `threads` * `workers`.
# Workers do not work on JRuby or Windows (both of which do not support
# processes).
#
# workers ENV.fetch("WEB_CONCURRENCY") { 2 }

# Use the `preload_app!` method when specifying a `workers` number.
# This directive tells Puma to first boot the application and load code
# before forking the application. This takes advantage of Copy On Write
# process behavior so workers use less memory.
#
# preload_app!

# Allow puma to be restarted by `rails restart` command.
plugin :tmp_restart

# Development listeners, reachable from the LAN:
#   http://10.0.0.72:<HTTP_PORT, default 3000>   https://10.0.0.72:<SSL_PORT, default 3001>
# They must be defined here, not via `rails server -b/-p` or ENV["PORT"]: when
# Rails passes a host or port, Puma clears all binds from this file (ssl_bind too).
# The certificate is issued by the local minica CA; trust ~/minica/minica.pem in
# the browser's OS. Override with SSL_KEY / SSL_CERT; HTTPS is skipped if missing.
if ENV.fetch("RAILS_ENV", "development") == "development"
  bind "tcp://0.0.0.0:#{ENV.fetch("HTTP_PORT", "3000")}"

  ssl_key  = ENV.fetch("SSL_KEY",  File.expand_path("~/minica/10.0.0.72/key.pem"))
  ssl_cert = ENV.fetch("SSL_CERT", File.expand_path("~/minica/10.0.0.72/cert.pem"))
  if File.exist?(ssl_key) && File.exist?(ssl_cert)
    ssl_bind "0.0.0.0", ENV.fetch("SSL_PORT", "3001"), { key: ssl_key, cert: ssl_cert }
  end
end
