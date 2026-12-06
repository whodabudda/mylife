#!/bin/bash
# Waits for the host MySQL, prepares the DB, then runs the given command.
set -e
rm -f tmp/pids/server.pid

for i in $(seq 1 30); do
  if bin/rails runner 'ActiveRecord::Base.connection.execute("SELECT 1")' >/dev/null 2>&1; then
    break
  fi
  echo "entrypoint: waiting for database ($i)..."
  sleep 2
done

bin/rails db:prepare
exec "$@"
