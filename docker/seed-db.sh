#!/bin/bash
# Copies mylife_development into mylife_docker_test on the host MySQL.
# Only the test schema is dropped/recreated; mylife_development is only read.
set -euo pipefail
export MYSQL_PWD=mylife
M="mysql -umylife -h127.0.0.1"
$M -e "DROP DATABASE IF EXISTS mylife_docker_test; CREATE DATABASE mylife_docker_test;"
mysqldump -umylife -h127.0.0.1 --single-transaction --no-tablespaces --set-gtid-purged=OFF mylife_development \
  | $M mylife_docker_test
$M -e "SELECT COUNT(*) AS tables_copied FROM information_schema.tables WHERE table_schema='mylife_docker_test';"
